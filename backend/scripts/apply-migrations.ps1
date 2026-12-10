param(
    [switch]$AllowDestructive,
    [string]$Database = "fixkaro",
    [string]$User = "postgres",
    [string]$DbHost = "localhost",
    [int]$Port = 5432
)

$ErrorActionPreference = "Stop"

# 1. Ask password once securely
$securePass = Read-Host -Prompt "Enter PostgreSQL password for '$User'" -AsSecureString
$bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePass)
$plainPass = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
[System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
$env:PGPASSWORD = $plainPass

# 2. Auto-detect psql and pg_dump (highest version)
$pgBins = Get-ChildItem -Path "C:\Program Files\PostgreSQL" -Directory -ErrorAction SilentlyContinue |
    Sort-Object { [int]($_.Name -replace '\D','') } -Descending

$pgBinDir = $null
foreach ($dir in $pgBins) {
    $candidate = Join-Path $dir.FullName "bin"
    if ((Test-Path (Join-Path $candidate "psql.exe")) -and (Test-Path (Join-Path $candidate "pg_dump.exe"))) {
        $pgBinDir = $candidate
        break
    }
}

if (-not $pgBinDir) {
    Write-Error "PostgreSQL bin directory (with psql.exe and pg_dump.exe) not found under C:\Program Files\PostgreSQL"
    exit 1
}

$psql = Join-Path $pgBinDir "psql.exe"
$pgDump = Join-Path $pgBinDir "pg_dump.exe"

# 3. Run prisma migrate status and parse pending migrations
$backendDir = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $backendDir

try {
    $statusOutput = & npx prisma migrate status 2>&1
    $statusText = $statusOutput -join "`n"

    $pending = @()
    $capture = $false
    foreach ($line in ($statusOutput -split "`r?`n")) {
        if ($line -match "Following migration.*have not yet been applied" -or $line -match "unapplied migrations") {
            $capture = $true
            continue
        }
        if ($capture) {
            if ($line -match '^\s*([0-9]{14}_[a-zA-Z0-9_]+)') {
                $pending += $matches[1]
            } elseif ($line -match '^\s*$' -or $line -match '^\s*-') {
                if ($pending.Count -gt 0 -and $line -match '^\s*$') {
                    $capture = $false
                }
            }
        }
    }

    # Fallback parse: scan lines starting with numbers
    if ($pending.Count -eq 0) {
        foreach ($line in ($statusOutput -split "`r?`n")) {
            if ($line -match '^\s*([0-9]{14}_[a-zA-Z0-9_]+)') {
                $mName = $matches[1]
                if ($statusText -match "not yet been applied.*$mName" -or $statusText -match "unapplied.*$mName") {
                    $pending += $mName
                }
            }
        }
    }

    # 4. If none pending: print and exit
    if ($pending.Count -eq 0 -and ($statusText -match "Database schema is up to date" -or $statusText -match "No pending migrations")) {
        Write-Host "Up to date" -ForegroundColor Green
        return
    }

    if ($pending.Count -eq 0) {
        Write-Host "Up to date" -ForegroundColor Green
        return
    }

    Write-Host "Found $($pending.Count) pending migration(s):" -ForegroundColor Cyan
    $pending | ForEach-Object { Write-Host "  - $_" }

    # 5. Scan pending SQL for destructive statements
    $destructiveRegex = '(?i)\b(DROP\s+TABLE|DROP\s+COLUMN|DELETE\s+FROM|TRUNCATE)\b'
    foreach ($mName in $pending) {
        $sqlPath = Join-Path $backendDir "prisma\migrations\$mName\migration.sql"
        if (-not (Test-Path $sqlPath)) {
            Write-Error "Migration file not found: $sqlPath"
            exit 1
        }

        $lines = Get-Content $sqlPath
        for ($i = 0; $i -lt $lines.Count; $i++) {
            $line = $lines[$i]
            # Strip comments
            $codeLine = $line -replace '--.*$', ''
            if ($codeLine -match $destructiveRegex) {
                Write-Host "DESTRUCTIVE STATEMENT DETECTED: '$($matches[1])'" -ForegroundColor Red
                Write-Host "File: $sqlPath" -ForegroundColor Yellow
                Write-Host "Line $($i + 1): $line" -ForegroundColor Yellow
                if (-not $AllowDestructive) {
                    Write-Error "Aborting: Destructive statement found. Re-run with -AllowDestructive to proceed."
                    exit 1
                }
            }
        }
    }

    # 6. Backup first
    $backupDir = "C:\FixKaro_backups"
    if (-not (Test-Path $backupDir)) {
        New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
    }
    $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $backupFile = Join-Path $backupDir "fixkaro_pre_$timestamp.dump"

    Write-Host "Backing up database '$Database' to $backupFile..." -ForegroundColor Cyan
    & $pgDump -h $DbHost -p $Port -U $User -F c -d $Database -f $backupFile 2>&1 | Out-Host

    if (-not (Test-Path $backupFile)) {
        Write-Error "Backup failed: File was not created."
        exit 1
    }

    $backupSize = (Get-Item $backupFile).Length
    if ($backupSize -le 0) {
        Write-Error "Backup failed: File size is 0 bytes."
        exit 1
    }
    Write-Host "Backup completed ($([math]::Round($backupSize / 1MB, 2)) MB)" -ForegroundColor Green

    # 7. Apply each pending migration in order
    foreach ($mName in $pending) {
        $sqlPath = Join-Path $backendDir "prisma\migrations\$mName\migration.sql"
        Write-Host "Applying: $mName ..." -ForegroundColor Cyan

        $psqlOutput = & $psql -h $DbHost -p $Port -U $User -d $Database -v ON_ERROR_STOP=1 --single-transaction -f $sqlPath 2>&1
        if ($LASTEXITCODE -ne 0) {
            Write-Host "FAILED at $mName" -ForegroundColor Red
            $lastErrors = ($psqlOutput | Select-Object -Last 10) -join "`n"
            Write-Host $lastErrors -ForegroundColor Red
            exit 1
        }

        # On success mark as applied in prisma
        $resolveOutput = & npx prisma migrate resolve --applied $mName 2>&1
        if ($LASTEXITCODE -ne 0) {
            Write-Host "FAILED resolving $mName in Prisma: $($resolveOutput -join "`n")" -ForegroundColor Red
            exit 1
        }
        Write-Host "Applied and resolved: $mName" -ForegroundColor Green
    }

    # 8. Finally run prisma migrate status and print last 5 lines
    Write-Host "`nFinal Migration Status:" -ForegroundColor Cyan
    $finalStatus = & npx prisma migrate status 2>&1
    $finalStatus | Select-Object -Last 5 | ForEach-Object { Write-Host $_ }

} finally {
    Pop-Location
    $env:PGPASSWORD = $null
}
