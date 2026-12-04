# =============================================================================
# Module 4 (laptop route): build, load and verify the core-banking database on
# the PostgreSQL installed on your own computer. Windows PowerShell.
#
#   cd <your project folder>
#   powershell -ExecutionPolicy Bypass -File scripts\local\setup_postgres.ps1
#
# Settings (optional, defaults in brackets):
#   $env:PGHOST [localhost]  $env:PGPORT [5432]  $env:PGUSER [postgres]
# The password is asked once, kept only in this PowerShell process, and
# cleared at the end. It is never printed or saved.
# =============================================================================
$ErrorActionPreference = "Stop"
$db = "corebanking"

# Run from the project root (the \copy paths in run_all.psql are relative to it).
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..")
Set-Location $root

if (-not (Get-Command psql -ErrorAction SilentlyContinue)) {
    Write-Host "psql not found. Add PostgreSQL's bin folder to PATH, for example:"
    Write-Host '  $env:Path += ";C:\Program Files\PostgreSQL\17\bin"'
    exit 1
}
if (-not $env:PGHOST) { $env:PGHOST = "localhost" }
if (-not $env:PGPORT) { $env:PGPORT = "5432" }
if (-not $env:PGUSER) { $env:PGUSER = "postgres" }
$env:PGCLIENTENCODING = "UTF8"

Write-Host "Server: $($env:PGHOST):$($env:PGPORT)  User: $($env:PGUSER)  Database: $db"
$secure = Read-Host "Password for $($env:PGUSER) (not shown)" -AsSecureString
$env:PGPASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
                      [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
try {
    Write-Host "`n=== 0. Connection and database ==="
    $version = psql -X -A -t -d postgres -c "SHOW server_version"
    if ($LASTEXITCODE -ne 0) { throw "Can't connect. Check that PostgreSQL is running, and the user and password." }
    Write-Host "connected: PostgreSQL $version"
    $exists = psql -X -A -t -d postgres -c "SELECT 1 FROM pg_database WHERE datname = '$db'"
    if ($exists -eq "1") { Write-Host "exists : $db" }
    else {
        psql -X -q -d postgres -c "CREATE DATABASE $db"
        if ($LASTEXITCODE -ne 0) { throw "Could not create database $db." }
        Write-Host "created: $db"
    }

    Write-Host "`n=== 1-4. Schema, CSV load, summary (sql/postgres/run_all.psql) ==="
    psql -X -d $db -f sql/postgres/run_all.psql
    if ($LASTEXITCODE -ne 0) { throw "run_all.psql stopped with an error (see the message above)." }

    Write-Host "`n=== 5. Verification (sql/postgres/07_verify.sql) ==="
    psql -X -d $db -f sql/postgres/07_verify.sql
}
finally {
    $env:PGPASSWORD = $null
}
Write-Host "`nNext: open psql with  psql -d $db  and follow the lab from Step 5."
