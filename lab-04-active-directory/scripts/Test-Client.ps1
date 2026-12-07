<#
.SYNOPSIS
  Run on CLIENT01 while logged in as a domain user (no admin rights needed).
  Checks the domain join, DHCP, DNS and that Group Policy and share
  permissions apply to *this* user the way the design says.
.EXAMPLE
  Logged in as a Finance user:   .\Test-Client.ps1
#>
$Domain = 'corp.mackall.lab'; $DC = 'DC01'; $DCAddress = '192.168.56.10'; $Gateway = '192.168.56.101'
$Departments = @('IT', 'HR', 'Finance', 'Sales', 'Operations')
$results = New-Object System.Collections.Generic.List[object]
function Check([string]$Id, [string]$What, [scriptblock]$Test) {
    try { $ok = [bool](& $Test); $note = '' } catch { $ok = $false; $note = $_.Exception.Message }
    $results.Add([pscustomobject]@{ Id = $Id; Check = $What; Result = $(if ($ok) { 'PASS' } else { 'FAIL' }); Note = $note })
}

# Who am I, and which department? (read from AD with no extra modules)
$me = ([adsisearcher]"(samaccountname=$env:USERNAME)").FindOne().Properties
$dept = [string]$me.department[0]
Write-Host "User: $env:USERDOMAIN\$env:USERNAME   Department: $dept   Computer: $env:COMPUTERNAME`n"

$ip = Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway } | Select-Object -First 1
$addr = @($ip.IPv4Address.IPAddress)[0]

Check 'C1' "Computer is joined to $Domain"           { (Get-CimInstance Win32_ComputerSystem).Domain -eq $Domain }
Check 'C2' 'Address came from the DC (192.168.56.150-199)' { $last = [int]($addr.Split('.')[3]); $addr -like '192.168.56.*' -and $last -ge 150 -and $last -le 199 }
Check 'C3' "Default gateway is the firewall ($Gateway)" { $ip.IPv4DefaultGateway.NextHop -eq $Gateway }
Check 'C4' "DNS server is the DC ($DCAddress)"        { $ip.DNSServer.ServerAddresses -contains $DCAddress }
Check 'C5' "$DC.$Domain resolves"                     { Resolve-DnsName "$DC.$Domain" -ErrorAction Stop }
Check 'C6' 'Internet works through the firewall'     { (Invoke-WebRequest 'http://example.com' -UseBasicParsing -TimeoutSec 10).StatusCode -eq 200 }
Check 'C7' 'Logged on with a domain account'         { $env:USERDOMAIN -eq 'CORP' }

# Group Policy
$sys = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\System'
Check 'G1' 'Screen lock after 15 min (Workstation Security GPO)' { (Get-ItemProperty $sys -ErrorAction Stop).InactivityTimeoutSecs -eq 900 }
Check 'G2' 'Logon banner set (Workstation Security GPO)'         { (Get-ItemProperty $sys -ErrorAction Stop).LegalNoticeCaption -like 'CORP*' }
$cpBlocked = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer' -ErrorAction SilentlyContinue).NoControlPanel -eq 1
if ($dept -eq 'IT') {
    Check 'G3' 'Control Panel allowed (IT is excluded from the restriction)' { -not $cpBlocked }
} else {
    Check 'G3' "Control Panel blocked for $dept"                         { $cpBlocked }
}
Check 'G4' "S: is mapped to \\$DC\$dept"             { (Get-PSDrive S -ErrorAction Stop).DisplayRoot -eq "\\$DC\$dept" }

# Share permissions: own department yes, every other department no
foreach ($d in $Departments) {
    $unc = "\\$DC\$d"
    if ($d -eq $dept) {
        Check "F-$d" "Can open and write to $unc" {
            $f = Join-Path $unc "test-$env:USERNAME.txt"
            Set-Content $f 'write test' -ErrorAction Stop; Remove-Item $f -ErrorAction Stop; $true }
    } else {
        Check "F-$d" "Blocked from $unc" { -not (Test-Path "$unc\README.txt" -ErrorAction SilentlyContinue) }
    }
}

$results | Format-Table -AutoSize
$pass = @($results | Where-Object Result -eq 'PASS').Count
Write-Host "$pass of $($results.Count) checks passed" -ForegroundColor $(if ($pass -eq $results.Count) { 'Green' } else { 'Yellow' })
