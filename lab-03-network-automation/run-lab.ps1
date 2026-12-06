# One-step runner for Lab 3 on Windows.
#   Right-click this file > "Run with PowerShell", or in a terminal:
#   powershell -ExecutionPolicy Bypass -File .\run-lab.ps1
#
# It sets up Python packages (first run only), asks for the device login,
# then runs the tests, a config backup and a health check. It never changes
# device config: the push script runs in dry-run mode only.

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    Write-Host "Python isn't installed. Get it from python.org (check 'Add python.exe to PATH'), then run this again." -ForegroundColor Yellow
    exit 1
}

if (-not (Test-Path ".venv")) {
    Write-Host "First run: setting up Python packages..." -ForegroundColor Cyan
    python -m venv .venv
    .\.venv\Scripts\python.exe -m pip install --quiet --upgrade pip
    .\.venv\Scripts\python.exe -m pip install --quiet -r requirements-dev.txt
}
$py = ".\.venv\Scripts\python.exe"

Write-Host "`n== Unit tests ==" -ForegroundColor Cyan
& $py -m pytest -q

Write-Host "`nUse the hostname, username and password from the DevNet sandbox Quick Access tab." -ForegroundColor Cyan
$env:NET_USERNAME = Read-Host "Device username"
$secure = Read-Host "Device password" -AsSecureString
$env:NET_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))

try {
    Write-Host "`n== Backup ==" -ForegroundColor Cyan
    & $py scripts\backup_configs.py --inventory inventory.yaml

    Write-Host "`n== Health check ==" -ForegroundColor Cyan
    & $py scripts\health_check.py --inventory inventory.yaml --report health_report.csv

    Write-Host "`n== Config push (dry run only) ==" -ForegroundColor Cyan
    & $py scripts\push_config.py --inventory inventory.yaml --snippet snippets\standard_baseline.txt
}
finally {
    Remove-Item Env:NET_PASSWORD -ErrorAction SilentlyContinue
}

Write-Host "`nDone. Copy the output above into sample-run.md (it has no passwords in it)." -ForegroundColor Green
