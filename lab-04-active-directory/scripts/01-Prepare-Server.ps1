<#
.SYNOPSIS
  Step 1 on the new Windows Server VM: static IP, DNS, computer name, then reboot.
  Run in an elevated PowerShell window on the server.
#>
. "$PSScriptRoot\Lab-Config.ps1"
$ErrorActionPreference = 'Stop'

$nic = Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1
if (-not $nic) { throw 'No connected network adapter found.' }
Write-Host "Configuring $($nic.Name) with $($Lab.DCAddress)/$($Lab.PrefixLength), gateway $($Lab.Gateway)"

# Remove any DHCP address and old default route, then set the static address
Set-NetIPInterface -InterfaceIndex $nic.ifIndex -Dhcp Disabled
Get-NetIPAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Remove-NetIPAddress -Confirm:$false
Get-NetRoute -InterfaceIndex $nic.ifIndex -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
    Remove-NetRoute -Confirm:$false
New-NetIPAddress -InterfaceIndex $nic.ifIndex -IPAddress $Lab.DCAddress `
    -PrefixLength $Lab.PrefixLength -DefaultGateway $Lab.Gateway | Out-Null

# Until AD DS installs its own DNS, point at public DNS so updates and downloads work
Set-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -ServerAddresses $Lab.Forwarders

if ($env:COMPUTERNAME -ne $Lab.DCName) {
    Set-NextStep '02-Promote-DC.ps1'
    Rename-Computer -NewName $Lab.DCName -Force
    Write-Host "Renamed to $($Lab.DCName). Rebooting in 10 seconds..."
    Start-Sleep 10
    Restart-Computer -Force
} else {
    Write-Host 'Name already set. Next: run 02-Promote-DC.ps1'
}
