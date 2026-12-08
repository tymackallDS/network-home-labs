<#
.SYNOPSIS
  Step 3 (after the reboot, log in as CORP\Administrator):
  DNS forwarders and reverse zone, and a DHCP scope that hands out the DC as DNS
  and the firewall as the default gateway.
#>
. "$PSScriptRoot\Lab-Config.ps1"
$ErrorActionPreference = 'Stop'

# --- DNS -------------------------------------------------------------------
# The DC answers for corp.mackall.lab itself and forwards everything else.
Set-DnsServerForwarder -IPAddress $Lab.Forwarders
if (-not (Get-DnsServerZone -Name '56.168.192.in-addr.arpa' -ErrorAction SilentlyContinue)) {
    Add-DnsServerPrimaryZone -NetworkId '192.168.56.0/24' -ReplicationScope Domain
}
# The DC must use itself for DNS, or domain joins and logons fail
$nic = Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1
Set-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -ServerAddresses '127.0.0.1'

# --- DHCP ------------------------------------------------------------------
Install-WindowsFeature DHCP -IncludeManagementTools | Out-Null
if (-not (Get-DhcpServerInDC | Where-Object IPAddress -eq $Lab.DCAddress)) {
    Add-DhcpServerInDC -DnsName "$($Lab.DCName).$($Lab.DomainName)" -IPAddress $Lab.DCAddress
}
# Clears the "configuration not complete" flag in Server Manager
Set-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\ServerManager\Roles\12' -Name ConfigurationState -Value 2 -ErrorAction SilentlyContinue

if (-not (Get-DhcpServerv4Scope -ScopeId $Lab.ScopeNetwork -ErrorAction SilentlyContinue)) {
    Add-DhcpServerv4Scope -Name $Lab.ScopeName -StartRange $Lab.ScopeStart -EndRange $Lab.ScopeEnd `
        -SubnetMask $Lab.ScopeMask -LeaseDuration 8.00:00:00 -State Active
}
Set-DhcpServerv4OptionValue -ScopeId $Lab.ScopeNetwork `
    -Router $Lab.Gateway -DnsServer $Lab.DCAddress -DnsDomain $Lab.DomainName
# Clients register their names in DNS through the DHCP server
Set-DhcpServerv4DnsSetting -ScopeId $Lab.ScopeNetwork -DynamicUpdates Always -DeleteDnsRROnLeaseExpiry $true

Restart-Service DHCPServer
Get-DhcpServerv4Scope | Format-Table ScopeId, Name, StartRange, EndRange, State
Write-Host 'Next: run 04-Build-Directory.ps1'
