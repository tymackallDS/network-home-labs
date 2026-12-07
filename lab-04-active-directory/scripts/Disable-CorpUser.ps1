<#
.SYNOPSIS
  Offboard an employee: disable the account, scramble the password, record and
  remove group memberships, and move it to OU=Disabled Users. Nothing is deleted,
  so the account can be restored if needed.
.EXAMPLE
  .\Disable-CorpUser.ps1 -SamAccountName jsmith -Ticket REQ-1043
#>
param(
    [Parameter(Mandatory)] [string]$SamAccountName,
    [string]$Ticket = 'n/a'
)
. "$PSScriptRoot\Lab-Config.ps1"
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

$user = Get-ADUser $SamAccountName -Properties MemberOf, Department
$groups = $user.MemberOf | ForEach-Object { (Get-ADGroup $_).Name }

Disable-ADAccount $user
# Random password so any session or saved credential stops working
$bytes = New-Object byte[] 24
[System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
Set-ADAccountPassword $user -Reset -NewPassword (ConvertTo-SecureString ([Convert]::ToBase64String($bytes) + 'a1!') -AsPlainText -Force)

foreach ($g in $user.MemberOf) { Remove-ADGroupMember -Identity $g -Members $user -Confirm:$false }
Set-ADUser $user -Description "Disabled $(Get-Date -Format yyyy-MM-dd), ticket $Ticket. Was in: $($groups -join ', ')" -Clear manager
Move-ADObject $user.DistinguishedName -TargetPath $Lab.DisabledOU

Write-Host "Disabled $SamAccountName ($($user.Department)); removed from: $($groups -join ', '); moved to Disabled Users"
