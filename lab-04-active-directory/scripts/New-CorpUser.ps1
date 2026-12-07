<#
.SYNOPSIS
  Onboard a new employee: account in the right department OU, department group,
  manager, and a one-time temporary password they must change at first logon.
.EXAMPLE
  .\New-CorpUser.ps1 -FirstName Dana -LastName Price -Department Finance -Title Accountant -Ticket REQ-1042
#>
param(
    [Parameter(Mandatory)] [string]$FirstName,
    [Parameter(Mandatory)] [string]$LastName,
    [Parameter(Mandatory)] [ValidateSet('IT', 'HR', 'Finance', 'Sales', 'Operations')] [string]$Department,
    [Parameter(Mandatory)] [string]$Title,
    [string]$Ticket = 'n/a'
)
. "$PSScriptRoot\Lab-Config.ps1"
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

# Username: first initial + last name, with a number added if it's taken (dprice, dprice2, ...)
$base = ($FirstName.Substring(0, 1) + $LastName).ToLower() -replace '[^a-z0-9]', ''
$sam = $base; $n = 1
while (Get-ADUser -Filter "SamAccountName -eq '$sam'") { $n++; $sam = "$base$n" }

# Temporary password: 16 random characters from a set without look-alikes (no O/0, l/1)
$chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#$%*?'
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$bytes = New-Object byte[] 16; $rng.GetBytes($bytes)
$temp = -join ($bytes | ForEach-Object { $chars[$_ % $chars.Length] })
$secure = ConvertTo-SecureString $temp -AsPlainText -Force

$manager = Get-ADUser -SearchBase (Get-DeptOU $Department) -Filter "Title -like '*Manager'" | Select-Object -First 1

New-ADUser -Name "$FirstName $LastName" -GivenName $FirstName -Surname $LastName `
    -SamAccountName $sam -UserPrincipalName "$sam@$($Lab.DomainName)" -DisplayName "$FirstName $LastName" `
    -Title $Title -Department $Department -Company 'CORP' `
    -Description "Onboarded $(Get-Date -Format yyyy-MM-dd), ticket $Ticket" `
    -Path (Get-DeptOU $Department) -AccountPassword $secure -ChangePasswordAtLogon $true -Enabled $true
Add-ADGroupMember (Get-GlobalGroup $Department) -Members $sam
if ($manager) { Set-ADUser $sam -Manager $manager }

Write-Host "Created $sam ($FirstName $LastName), $Title, $Department"
Write-Host "Groups: $(Get-GlobalGroup $Department)   Manager: $($manager.Name)"
Write-Host "Temporary password (give it to the user securely, shown once): $temp"
