<#
.SYNOPSIS
  Step 2: install Active Directory Domain Services and DNS, and create the forest.
  The server reboots by itself when it finishes.
#>
. "$PSScriptRoot\Lab-Config.ps1"
$ErrorActionPreference = 'Stop'

Install-WindowsFeature AD-Domain-Services, DNS -IncludeManagementTools | Out-Null

# The Directory Services Restore Mode password is for recovering AD. Typed, never saved.
$dsrm = Read-Host 'Choose a Directory Services Restore Mode (DSRM) password' -AsSecureString

Set-NextStep 'Build-All.ps1'
Import-Module ADDSDeployment
Install-ADDSForest `
    -DomainName $Lab.DomainName `
    -DomainNetbiosName $Lab.NetBIOSName `
    -InstallDns `
    -SafeModeAdministratorPassword $dsrm `
    -Force
