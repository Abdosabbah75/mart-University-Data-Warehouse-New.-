$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$configPath = Join-Path $root "config/settings.json"
if (-not (Test-Path $configPath)) {
    throw "Missing config/settings.json. Copy config/settings.example.json to config/settings.json and set your SQL Server name."
}
$config = Get-Content $configPath -Raw | ConvertFrom-Json
$sql = $config.sql_server
if (-not $sql.trusted_connection) {
    throw "This helper currently supports Windows Integrated Authentication only. Use the manual SQL setup steps for SQL authentication; never put passwords in this script."
}
if (-not (Get-Command sqlcmd -ErrorAction SilentlyContinue)) {
    throw "sqlcmd was not found. Install SQL Server command-line utilities and ensure sqlcmd is on PATH."
}
if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    throw "Python was not found. Install Python 3.10+ and ensure python is on PATH."
}

$server = [string]$sql.server
$database = [string]$sql.database
Write-Host "Creating database if it does not exist: $database"
$databaseLiteral = $database.Replace("'", "''")
$databaseIdentifier = $database.Replace("]", "]]")
$createDb = "IF DB_ID(N'$databaseLiteral') IS NULL CREATE DATABASE [$databaseIdentifier];"
& sqlcmd -S $server -E -d master -b -Q $createDb
if ($LASTEXITCODE -ne 0) { throw "Database creation/check failed." }

Write-Host "Applying database objects..."
& sqlcmd -S $server -E -d $database -b -i "sql/01_create_database_objects.sql"
if ($LASTEXITCODE -ne 0) { throw "DDL deployment failed." }

Write-Host "Deploying warehouse load procedure..."
& sqlcmd -S $server -E -d $database -b -i "sql/02_load_staging_to_warehouse.sql"
if ($LASTEXITCODE -ne 0) { throw "Stored procedure deployment failed." }

Write-Host "Installing Python dependency..."
& python -m pip install -r requirements.txt
if ($LASTEXITCODE -ne 0) { throw "Python dependency installation failed." }

Write-Host "Loading six sample feeds..."
& (Join-Path $root "scripts/run_sample_etl.ps1")
if ($LASTEXITCODE -ne 0) { throw "Sample ETL failed." }

Write-Host "Verifying warehouse counts and referential integrity..."
& sqlcmd -S $server -E -d $database -b -i "sql/03_verify_sample_load.sql"
if ($LASTEXITCODE -ne 0) { throw "Warehouse verification failed. Inspect audit.ETL_ErrorLog." }

Write-Host "SUCCESS: database setup, sample ETL, and acceptance checks completed."
