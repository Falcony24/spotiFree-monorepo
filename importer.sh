#!/bin/sh
set -eu

# ============================================================
# Configuration
# ============================================================
DUMP_DIR=${DUMP_DIR:-/dumps}
LOG_FILE=${LOG_FILE:-/var/log/importer.log}
MAX_RETRIES=${MAX_RETRIES:-3}
RETRY_DELAY=${RETRY_DELAY:-5}

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log() { printf '%b[%s]%b %s\n' "$GREEN" "$(date '+%H:%M:%S')" "$NC" "$*" | tee -a "$LOG_FILE"; }
warn() { printf '%b[%s] WARNING:%b %s\n' "$YELLOW" "$(date '+%H:%M:%S')" "$NC" "$*" | tee -a "$LOG_FILE"; }
error() { printf '%b[%s] ERROR:%b %s\n' "$RED" "$(date '+%H:%M:%S')" "$NC" "$*" | tee -a "$LOG_FILE"; }
info() { printf '%b[%s]%b %s\n' "$BLUE" "$(date '+%H:%M:%S')" "$NC" "$*" | tee -a "$LOG_FILE"; }

# ============================================================
# Helpers
# ============================================================
retry() {
  retry_count=$MAX_RETRIES
  retry_delay=$RETRY_DELAY
  until "$@"; do
    retry_count=$((retry_count - 1))
    if [ "$retry_count" -eq 0 ]; then
      error "Command failed after $MAX_RETRIES attempts: $*"
      return 1
    fi
    warn "Command failed: $* - retrying in ${retry_delay}s ($retry_count left)"
    sleep "$retry_delay"
  done
}

import_table() {
  table=$1
  file="${DUMP_DIR}/${table}"

  if [ ! -f "$file" ]; then
    warn "File not found: $file - skipping $table"
    return 0
  fi

  start_time=$(date +%s)
  rows_before=$(psql -tA -v ON_ERROR_STOP=1 -c "SELECT COUNT(*) FROM $table;")

  info "Importing $table ..."

  # Both commands must use the same psql session: the replication role is
  # session-local and therefore cannot be set by a separate psql invocation.
  retry psql -v ON_ERROR_STOP=1 \
    -c "SET session_replication_role = replica;" \
    -c "\copy $table FROM '$file' WITH (FORMAT csv, DELIMITER E'\t', NULL '\N', QUOTE E'\b')"

  rows_after=$(psql -tA -v ON_ERROR_STOP=1 -c "SELECT COUNT(*) FROM $table;")
  imported=$((rows_after - rows_before))
  duration=$(($(date +%s) - start_time))

  log "  OK $table: +${imported} rows in ${duration}s"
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

  # Move extracted files to the dump directory if needed.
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

  total_deleted=0

  for pattern in 'mb:*' 'search:*'; do
    keys=$(redis-cli -h "${REDIS_HOST:-redis}" -p "${REDIS_PORT:-6379}" --scan --pattern "$pattern" 2>/dev/null | wc -l)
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
  artist_count=$(psql -tA -v ON_ERROR_STOP=1 -c "SELECT COUNT(*) FROM artist;")
  if [ "$artist_count" -gt 1000 ]; then
    log "Data already exists (artist count = $artist_count). Skipping import."
    log "=== Importer Finished (skipped) ==="
    return 0
  fi

  # Extract dumps if archives present
  extract_dumps

  # Import order: lookup tables first, then core, then relationships.
  # Foreign-key checks are disabled per import session in import_table.
  for table in artist_type gender language script release_group_primary_type \
               release_group_secondary_type release_status release_packaging medium_format; do
    import_table "$table"
  done

  # Area (referenced by artist)
  import_table "area"

  # Core entities
  for table in artist artist_credit release_group release medium recording; do
    import_table "$table"
  done

  # Relationship tables
  for table in artist_credit_name release_group_secondary_type_join release_country \
               release_unknown_country release_meta track isrc tag artist_tag \
               release_group_tag recording_tag; do
    import_table "$table"
  done

  # Invalidate caches
  invalidate_redis_cache

  # Final stats
  log "=== Import Complete ==="
  stats=$(psql -v ON_ERROR_STOP=1 -c "
    SELECT 'artist' as table, COUNT(*) FROM artist
    UNION ALL SELECT 'release_group', COUNT(*) FROM release_group
    UNION ALL SELECT 'release', COUNT(*) FROM release
    UNION ALL SELECT 'recording', COUNT(*) FROM recording
    UNION ALL SELECT 'track', COUNT(*) FROM track;
  ")
  printf '%s\n' "$stats" | tee -a "$LOG_FILE"
}

main "$@"
