#!/bin/sh
set -euo pipefail

# ============================================================
# Configuration
# ============================================================
DUMP_DIR="/dumps"
LOG_FILE="/var/log/importer.log"
MAX_RETRIES=3
RETRY_DELAY=5

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log() { echo -e "${GREEN}[$(date '+%H:%M:%S')]${NC} $*" | tee -a "$LOG_FILE"; }
warn() { echo -e "${YELLOW}[$(date '+%H:%M:%S')] WARNING:${NC} $*" | tee -a "$LOG_FILE"; }
error() { echo -e "${RED}[$(date '+%H:%M:%S')] ERROR:${NC} $*" | tee -a "$LOG_FILE"; }
info() { echo -e "${BLUE}[$(date '+%H:%M:%S')]${NC} $*" | tee -a "$LOG_FILE"; }

# ============================================================
# Helpers
# ============================================================
retry() {
  local retries=$MAX_RETRIES
  local delay=$RETRY_DELAY
  until "$@"; do
    retries=$((retries - 1))
    if [ $retries -eq 0 ]; then
      error "Command failed after $MAX_RETRIES attempts: $*"
      return 1
    fi
    warn "Command failed: $* — retrying in ${delay}s ($retries left)"
    sleep $delay
  done
}

psql_exec() {
  retry psql -v ON_ERROR_STOP=1 -c "$1"
}

import_table() {
  local table=$1
  local file="${DUMP_DIR}/${table}"
  
  if [ ! -f "$file" ]; then
    warn "File not found: $file — skipping $table"
    return 0
  fi
  
  local start_time=$(date +%s)
  local rows_before=$(psql -t -c "SELECT COUNT(*) FROM $table;" 2>/dev/null | xargs || echo 0)
  
  info "Importing $table ..."
  
  # Use \copy meta-command (more efficient than SQL COPY)
  retry psql -v ON_ERROR_STOP=1 -c "\copy $table FROM '$file' WITH (FORMAT csv, DELIMITER E'\t', NULL '\N', QUOTE E'\b')"
  
  local rows_after=$(psql -t -c "SELECT COUNT(*) FROM $table;" 2>/dev/null | xargs || echo 0)
  local imported=$((rows_after - rows_before))
  local duration=$(($(date +%s) - start_time))
  
  log "  ✓ $table: +${imported} rows in ${duration}s"
}

extract_dumps() {
  cd "$DUMP_DIR"
  
  if [ -f "mbdump.tar.bz2" ] && [ ! -d "mbdump" ]; then
    log "Extracting mbdump.tar.bz2..."
    retry tar -xjf mbdump.tar.bz2
  fi
  
  if [ -f "mbdump-derived.tar.bz2" ] && [ ! -d "mbdump-derived" ]; then
    log "Extracting mbdump-derived.tar.bz2..."
    retry tar -xjf mbdump-derived.tar.bz2
  fi
  
  # Move extracted files to dump dir if needed
  if [ -d "mbdump" ]; then
    mv mbdump/* . 2>/dev/null || true
  fi
  if [ -d "mbdump-derived" ]; then
    mv mbdump-derived/* . 2>/dev/null || true
  fi
}

invalidate_redis_cache() {
  if ! command -v redis-cli >/dev/null 2>&1; then
    warn "redis-cli not available; run 'npm run cache:clear' in API instead"
    return 0
  fi
  
  log "Flushing API cache (mb:*, search:*)..."
  
  local patterns=("mb:*" "search:*")
  local total_deleted=0
  
  for pattern in "${patterns[@]}"; do
    local keys=$(redis-cli -h "${REDIS_HOST:-redis}" -p "${REDIS_PORT:-6379}" --scan --pattern "$pattern" 2>/dev/null | wc -l)
    if [ "$keys" -gt 0 ]; then
      redis-cli -h "${REDIS_HOST:-redis}" -p "${REDIS_PORT:-6379}" --scan --pattern "$pattern" \
        | xargs -r redis-cli -h "${REDIS_HOST:-redis}" -p "${REDIS_PORT:-6379}" DEL >/dev/null
      total_deleted=$((total_deleted + keys))
      log "  Deleted $keys keys matching '$pattern'"
    fi
  done
  
  log "Cache invalidation complete: $total_deleted keys deleted"
}

# ============================================================
# Main
# ============================================================
main() {
  log "=== spotiFree MusicBrainz Importer Started ==="
  
  # Wait for database
  log "Waiting for database..."
  until retry psql -c '\q' 2>/dev/null; do
    sleep 2
  done
  log "Database ready"
  
  # Check if already imported
  local artist_count=$(psql -t -c "SELECT COUNT(*) FROM artist;" | xargs)
  if [ "$artist_count" -gt 1000 ]; then
    log "Data already exists (artist count = $artist_count). Skipping import."
    log "=== Importer Finished (skipped) ==="
    exit 0
  fi
  
  # Extract dumps if archives present
  extract_dumps
  
  # Disable FK checks for bulk load
  log "Disabling foreign key checks..."
  psql_exec "SET session_replication_role = replica;"
  
  # Trap to re-enable FK checks on exit
  trap 'psql_exec "SET session_replication_role = DEFAULT;" || true' EXIT
  
  # Import order: lookup tables first, then core, then relationships
  # Dictionary tables (no dependencies)
  for t in artist_type gender language script release_group_primary_type \
           release_group_secondary_type release_status release_packaging medium_format; do
    import_table "$t"
  done
  
  # Area (referenced by artist)
  import_table "area"
  
  # Core entities
  for t in artist artist_credit release_group release medium recording; do
    import_table "$t"
  done
  
  # Relationship tables
  for t in artist_credit_name release_group_secondary_type_join release_country \
           release_unknown_country release_meta track isrc tag artist_tag \
           release_group_tag recording_tag; do
    import_table "$t"
  done
  
  # Re-enable FK checks
  psql_exec "SET session_replication_role = DEFAULT;"
  trap - EXIT
  
  # Invalidate caches
  invalidate_redis_cache
  
  # Final stats
  log "=== Import Complete ==="
  psql -c "
    SELECT 'artist' as table, COUNT(*) FROM artist
    UNION ALL SELECT 'release_group', COUNT(*) FROM release_group
    UNION ALL SELECT 'release', COUNT(*) FROM release
    UNION ALL SELECT 'recording', COUNT(*) FROM recording
    UNION ALL SELECT 'track', COUNT(*) FROM track;
  " | tee -a "$LOG_FILE"
}

main "$@"