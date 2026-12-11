[CmdletBinding()]
param(
    [string]$DumpDir = (Join-Path $PSScriptRoot 'dumps'),
    [string]$LogFile = (Join-Path $PSScriptRoot 'importer.log'),
    [string]$DatabaseHost = $(if ($env:PGHOST) { $env:PGHOST } else { 'localhost' }),
    [int]$DatabasePort = $(if ($env:PGPORT) { [int]$env:PGPORT } else { 5432 }),
    [string]$Database = $(if ($env:PGDATABASE) { $env:PGDATABASE } else { $env:POSTGRES_DB }),
    [string]$User = $(if ($env:PGUSER) { $env:PGUSER } else { $env:POSTGRES_USER }),
    [string]$Password = $(if ($null -ne $env:PGPASSWORD) { $env:PGPASSWORD } else { $env:POSTGRES_PASSWORD }),
    [string]$RedisHost = $(if ($env:REDIS_HOST) { $env:REDIS_HOST } else { 'localhost' }),
    [int]$RedisPort = $(if ($env:REDIS_PORT) { [int]$env:REDIS_PORT } else { 6379 }),
    [int]$MaxRetries = 3,
    [int]$RetryDelay = 5
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-ImportLog {
    param(
        [Parameter(Mandatory)][string]$Message,
        [string]$Color = 'Green',
        [string]$Level = ''
    )

    $label = if ($Level) { " ${Level}:" } else { '' }
    $line = '[{0}]{1} {2}' -f (Get-Date -Format 'HH:mm:ss'), $label, $Message
    Write-Host $line -ForegroundColor $Color
    Add-Content -LiteralPath $script:LogFile -Value $line -Encoding utf8
}

function Write-ImportWarning {
    param([Parameter(Mandatory)][string]$Message)
    Write-ImportLog -Message $Message -Color Yellow -Level 'WARNING'
}

function Write-ImportError {
    param([Parameter(Mandatory)][string]$Message)
    Write-ImportLog -Message $Message -Color Red -Level 'ERROR'
}

function Invoke-ImportRetry {
    param(
        [Parameter(Mandatory)][scriptblock]$Command,
        [Parameter(Mandatory)][string]$Description
    )

    $retriesLeft = $script:MaxRetries
    while ($true) {
        try {
            return & $Command
        }
        catch {
            $retriesLeft--
            if ($retriesLeft -eq 0) {
                Write-ImportError "Command failed after $script:MaxRetries attempts: $Description"
                throw
            }

            Write-ImportWarning "Command failed: $Description - retrying in $script:RetryDelay seconds ($retriesLeft left)"
            Start-Sleep -Seconds $script:RetryDelay
        }
    }
}

function Invoke-ImportPsql {
    param([Parameter(ValueFromRemainingArguments)][string[]]$Arguments)

    $baseArguments = $script:PsqlBaseArguments
    & psql @baseArguments @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "psql exited with code $LASTEXITCODE."
    }
}

function Import-MusicBrainzTable {
    param([Parameter(Mandatory)][string]$Table)

    $file = Join-Path $script:DumpDir $Table
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        Write-ImportWarning "File not found: $file - skipping $Table"
        return
    }

    $startTime = Get-Date
    $rowsBefore = [long](Invoke-ImportRetry -Description "counting rows in $Table" -Command {
        Invoke-ImportPsql '-tA' '-v' 'ON_ERROR_STOP=1' '-c' "SELECT COUNT(*) FROM $Table;"
    })

    Write-ImportLog -Message "Importing $Table ..." -Color Cyan

    # psql accepts Windows paths with forward slashes. Escape quotes for SQL.
    $copyFile = $file.Replace('\', '/').Replace("'", "''")
    $copyCommand = "\copy $Table FROM '$copyFile' WITH (FORMAT csv, DELIMITER E'\t', NULL '\N', QUOTE E'\b')"

    # Both commands must use the same psql session because the replication
    # role is session-local. It resets automatically when psql disconnects.
    Invoke-ImportRetry -Description "importing $Table" -Command {
        Invoke-ImportPsql '-v' 'ON_ERROR_STOP=1' `
            '-c' 'SET session_replication_role = replica;' `
            '-c' $copyCommand
    }

    $rowsAfter = [long](Invoke-ImportRetry -Description "counting rows in $Table" -Command {
        Invoke-ImportPsql '-tA' '-v' 'ON_ERROR_STOP=1' '-c' "SELECT COUNT(*) FROM $Table;"
    })
    $imported = $rowsAfter - $rowsBefore
    $duration = [int]((Get-Date) - $startTime).TotalSeconds

    Write-ImportLog -Message "  OK ${Table}: +$imported rows in ${duration}s"
}

function Expand-MusicBrainzDumps {
    foreach ($archiveName in 'mbdump.tar.bz2', 'mbdump-derived.tar.bz2') {
        $archive = Join-Path $script:DumpDir $archiveName
        $extractedDirectory = Join-Path $script:DumpDir ([IO.Path]::GetFileNameWithoutExtension([IO.Path]::GetFileNameWithoutExtension($archiveName)))

        if ((Test-Path -LiteralPath $archive -PathType Leaf) -and
            -not (Test-Path -LiteralPath $extractedDirectory -PathType Container)) {
            Write-ImportLog "Extracting $archiveName..."
            Invoke-ImportRetry -Description "extracting $archiveName" -Command {
                & tar -xjf $archive -C $script:DumpDir
                if ($LASTEXITCODE -ne 0) {
                    throw "tar exited with code $LASTEXITCODE."
                }
            }
        }

        if (Test-Path -LiteralPath $extractedDirectory -PathType Container) {
            Get-ChildItem -LiteralPath $extractedDirectory -Force |
                Move-Item -Destination $script:DumpDir -Force
        }
    }
}

function Clear-MusicBrainzCache {
    if (-not (Get-Command redis-cli -ErrorAction SilentlyContinue)) {
        Write-ImportWarning "redis-cli not available; run 'npm run cache:clear' in API instead"
        return
    }

    Write-ImportLog 'Flushing API cache (mb:*, search:*)...'
    [long]$totalDeleted = 0

    foreach ($pattern in 'mb:*', 'search:*') {
        $keys = @(& redis-cli --host $script:RedisHost --port $script:RedisPort --scan --pattern $pattern)
        if ($LASTEXITCODE -ne 0) {
            throw "redis-cli SCAN exited with code $LASTEXITCODE."
        }

        # Delete in batches to stay below the Windows command-line length limit.
        for ($offset = 0; $offset -lt $keys.Count; $offset += 500) {
            $end = [Math]::Min($offset + 499, $keys.Count - 1)
            $batch = $keys[$offset..$end]
            [long]$deleted = & redis-cli --host $script:RedisHost --port $script:RedisPort DEL @batch
            if ($LASTEXITCODE -ne 0) {
                throw "redis-cli DEL exited with code $LASTEXITCODE."
            }
            $totalDeleted += $deleted
        }

        if ($keys.Count -gt 0) {
            Write-ImportLog "  Deleted $($keys.Count) keys matching '$pattern'"
        }
    }

    Write-ImportLog "Cache invalidation complete: $totalDeleted keys deleted"
}

function Start-MusicBrainzImport {
    Write-ImportLog '=== spotiFree MusicBrainz Importer Started ==='

    Write-ImportLog 'Waiting for database...'
    while ($true) {
        try {
            Invoke-ImportRetry -Description 'connecting to PostgreSQL' -Command {
                Invoke-ImportPsql '-c' '\q'
            }
            break
        }
        catch {
            Start-Sleep -Seconds 2
        }
    }
    Write-ImportLog 'Database ready'

    $artistCount = [long](Invoke-ImportPsql '-tA' '-v' 'ON_ERROR_STOP=1' '-c' 'SELECT COUNT(*) FROM artist;')
    if ($artistCount -gt 1000) {
        Write-ImportLog "Data already exists (artist count = $artistCount). Skipping import."
        Write-ImportLog '=== Importer Finished (skipped) ==='
        return
    }

    Expand-MusicBrainzDumps

    $tables = @(
        'artist_type', 'gender', 'language', 'script', 'release_group_primary_type',
        'release_group_secondary_type', 'release_status', 'release_packaging', 'medium_format',
        'area',
        'artist', 'artist_credit', 'release_group', 'release', 'medium', 'recording',
        'artist_credit_name', 'release_group_secondary_type_join', 'release_country',
        'release_unknown_country', 'release_meta', 'track', 'isrc', 'tag', 'artist_tag',
        'release_group_tag', 'recording_tag'
    )

    foreach ($table in $tables) {
        Import-MusicBrainzTable -Table $table
    }

    Clear-MusicBrainzCache

    Write-ImportLog '=== Import Complete ==='
    $statistics = @"
    SELECT 'artist' as table, COUNT(*) FROM artist
    UNION ALL SELECT 'release_group', COUNT(*) FROM release_group
    UNION ALL SELECT 'release', COUNT(*) FROM release
    UNION ALL SELECT 'recording', COUNT(*) FROM recording
    UNION ALL SELECT 'track', COUNT(*) FROM track;
"@
    Invoke-ImportPsql '-v' 'ON_ERROR_STOP=1' '-c' $statistics |
        Tee-Object -FilePath $script:LogFile -Append
}

if ([string]::IsNullOrWhiteSpace($Database) -or [string]::IsNullOrWhiteSpace($User)) {
    throw 'Database and user are required. Pass -Database and -User, or set PGDATABASE/PGUSER (or POSTGRES_DB/POSTGRES_USER).'
}
if ($MaxRetries -lt 1 -or $RetryDelay -lt 0) {
    throw 'MaxRetries must be at least 1 and RetryDelay cannot be negative.'
}
if (-not (Test-Path -LiteralPath $DumpDir -PathType Container)) {
    throw "Dump directory not found: $DumpDir"
}
$null = Get-Command psql -ErrorAction Stop

$logParent = Split-Path -Parent $LogFile
if ($logParent -and -not (Test-Path -LiteralPath $logParent)) {
    New-Item -ItemType Directory -Path $logParent -Force | Out-Null
}

$script:PsqlBaseArguments = @(
    '--host', $DatabaseHost,
    '--port', "$DatabasePort",
    '--username', $User,
    '--dbname', $Database,
    '--no-psqlrc'
)

$hadPreviousPassword = Test-Path Env:PGPASSWORD
$previousPassword = $env:PGPASSWORD

try {
    if ([string]::IsNullOrEmpty($Password)) {
        $script:PsqlBaseArguments += '--no-password'
        Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
    }
    else {
        $env:PGPASSWORD = $Password
    }

    Start-MusicBrainzImport
}
finally {
    if ($hadPreviousPassword) {
        $env:PGPASSWORD = $previousPassword
    }
    else {
        Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
    }
}
