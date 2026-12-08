<#
.SYNOPSIS
  Run on CLIENT01 (as the local admin you made during setup): checks the network
  came from the DC, sets Eastern time, copies Test-Client.ps1 to C:\Lab4, then joins
  corp.mackall.lab and restarts. Asks for CORP\Administrator's password.
#>
# Re-launch as administrator if needed (UAC)
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoExit -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit
}
$ErrorActionPreference = 'Stop'
$Domain = 'corp.mackall.lab'; $DCAddress = '192.168.56.10'

$ip = Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway } | Select-Object -First 1
Write-Host "Address: $($ip.IPv4Address.IPAddress)   Gateway: $($ip.IPv4DefaultGateway.NextHop)   DNS: $($ip.DNSServer.ServerAddresses -join ', ')"
if ($ip.DNSServer.ServerAddresses -notcontains $DCAddress) {
    throw "DNS isn't the DC ($DCAddress). Run 'ipconfig /renew' and check DC01's DHCP scope before joining."
}
Resolve-DnsName "_ldap._tcp.dc._msdcs.$Domain" -Type SRV | Out-Null
Write-Host "Found the domain controller through DNS." -ForegroundColor Green

Set-TimeZone -Id 'Eastern Standard Time'
New-Item -ItemType Directory C:\Lab4 -Force | Out-Null
Copy-Item "$PSScriptRoot\Test-Client.ps1" C:\Lab4\ -Force

$join = @{
    DomainName = $Domain
    Credential = Get-Credential "CORP\Administrator" -Message 'Account allowed to join computers to the domain'
    Restart    = $true
}
# Windows 11 setup gives a random DESKTOP-XXXX name; rename and join in one restart
if ($env:COMPUTERNAME -ne 'CLIENT01') { $join.NewName = 'CLIENT01' }
Add-Computer @join
