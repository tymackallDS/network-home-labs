# One-step runner for Lab 3 on Windows.
#   Right-click this file > "Run with PowerShell", or in a terminal:
#   powershell -ExecutionPolicy Bypass -File .\run-lab.ps1
#
# It sets up Python packages (first run only), asks for the device login,
# then runs the tests, a config backup and a health check. It never changes
# device config: the push script runs in dry-run mode only.

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

# Keep a copy of the run (prompts are recorded, typed passwords are not).
$log = "run-output-$(Get-Date -Format yyyyMMdd-HHmmss).txt"
Start-Transcript -Path $log | Out-Null

# Find a real Python 3 (skip the Microsoft Store "python" shortcut).
function Find-Python {
    if (Get-Command py -ErrorAction SilentlyContinue) { return @("py", "-3") }
    $cmd = Get-Command python -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -notlike "*WindowsApps*") { return @($cmd.Source) }
    $found = Get-ChildItem "$env:LOCALAPPDATA\Programs\Python\Python3*\python.exe", "$env:ProgramFiles\Python3*\python.exe" -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending | Select-Object -First 1
    if ($found) { return @($found.FullName) }
    return $null
}

if ((Test-Path ".venv") -and -not (Test-Path ".venv\Scripts\python.exe")) {
    Remove-Item -Recurse -Force ".venv"   # leftover from a failed first run
}

if (-not (Test-Path ".venv")) {
    $base = @(Find-Python)
    if (-not $base[0]) {
        Write-Host "Python 3 isn't installed. Get it from python.org, then run this again." -ForegroundColor Yellow
        Stop-Transcript | Out-Null
        exit 1
    }
    Write-Host "First run: setting up Python packages with $($base -join ' ')..." -ForegroundColor Cyan
    $exe = $base[0]; $baseArgs = @($base | Select-Object -Skip 1)
    & $exe @baseArgs -m venv .venv
    .\.venv\Scripts\python.exe -m pip install --quiet --upgrade pip
    .\.venv\Scripts\python.exe -m pip install --quiet -r requirements-dev.txt
}
$py = ".\.venv\Scripts\python.exe"

Write-Host "`n== Unit tests ==" -ForegroundColor Cyan
& $py -m pytest -q | Out-Host

Write-Host "`nUse the hostname, username and password from the DevNet sandbox page." -ForegroundColor Cyan
$default = "devnetsandboxiosxec9k.cisco.com"
$hostName = Read-Host "Sandbox hostname (press Enter for $default)"
if (-not $hostName) { $hostName = $default }
# Accept what people tend to paste: "https://host/", "ssh user@host", "user@host".
$hostName = $hostName.Trim() -replace '^ssh\s+', '' -replace '^[a-z]+://', '' -replace '^[^@]+@', '' -replace '[/:].*$', ''
Write-Host "Connecting to $hostName"
$inventory = "run-inventory.yaml"
@"
devices:
  - name: sandbox-iosxe
    host: $hostName
    device_type: cisco_ios
    port: 22
"@ | Set-Content -Encoding ascii $inventory
$env:NET_USERNAME = Read-Host "Device username"
$secure = Read-Host "Device password" -AsSecureString
$env:NET_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))

try {
    Write-Host "`n== SSH login check ==" -ForegroundColor Cyan
    & $py scripts\ssh_auth_check.py --inventory $inventory | Out-Host

    Write-Host "`n== Backup ==" -ForegroundColor Cyan
    & $py scripts\backup_configs.py --inventory $inventory | Out-Host

    Write-Host "`n== Health check ==" -ForegroundColor Cyan
    & $py scripts\health_check.py --inventory $inventory --report health_report.csv | Out-Host

    Write-Host "`n== Config push (dry run only) ==" -ForegroundColor Cyan
    & $py scripts\push_config.py --inventory $inventory --snippet snippets\standard_baseline.txt | Out-Host
}
finally {
    Remove-Item Env:NET_PASSWORD -ErrorAction SilentlyContinue
}

Stop-Transcript | Out-Null
Write-Host "`nDone. The output is saved in $log (no passwords in it)." -ForegroundColor Green
