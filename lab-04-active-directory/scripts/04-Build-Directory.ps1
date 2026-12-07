<#
.SYNOPSIS
  Step 4: OU structure, security groups (AGDLP), 150 users from users.csv,
  managers, and help desk delegation. Safe to run more than once.
#>
param([string]$CsvPath = "$PSScriptRoot\..\users.csv")
. "$PSScriptRoot\Lab-Config.ps1"
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

function New-OUIfMissing([string]$Name, [string]$Parent) {
    $dn = "OU=$Name,$Parent"
    if (-not (Get-ADOrganizationalUnit -Filter "DistinguishedName -eq '$dn'")) {
        New-ADOrganizationalUnit -Name $Name -Path $Parent -ProtectedFromAccidentalDeletion $true
        Write-Host "  OU     $dn"
    }
}
function New-GroupIfMissing([string]$Name, [string]$Scope, [string]$Description) {
    if (-not (Get-ADGroup -Filter "Name -eq '$Name'")) {
        New-ADGroup -Name $Name -GroupScope $Scope -GroupCategory Security -Path $Lab.GroupsOU -Description $Description
        Write-Host "  Group  $Name ($Scope)"
    }
}

# --- OUs -------------------------------------------------------------------
Write-Host 'Organizational units'
New-OUIfMissing 'CORP' $Lab.DomainDN
foreach ($ou in 'Users', 'Workstations', 'Groups', 'Disabled Users') { New-OUIfMissing $ou $Lab.RootOU }
foreach ($d in $Lab.Departments) { New-OUIfMissing $d $Lab.UsersOU }

# New computers joined to the domain land in Workstations instead of the default container,
# so the workstation Group Policy applies to them right away.
redircmp $Lab.WorkstationOU | Out-Null

# --- Groups (AGDLP) --------------------------------------------------------
Write-Host 'Groups'
foreach ($d in $Lab.Departments) {
    New-GroupIfMissing (Get-GlobalGroup $d) 'Global'      "All $d staff"
    New-GroupIfMissing (Get-ShareGroup $d)  'DomainLocal' "Modify access to the $d share"
    Add-ADGroupMember (Get-ShareGroup $d) -Members (Get-GlobalGroup $d)
}
New-GroupIfMissing 'GG-HelpDesk' 'Global' 'Help desk technicians: can reset passwords and unlock accounts'

# --- Users -----------------------------------------------------------------
$users = Import-Csv $CsvPath
Write-Host "Users ($($users.Count) in $CsvPath)"
$initial = Read-Host 'Initial password for all new users (they must change it at first logon)' -AsSecureString
$created = 0

foreach ($u in $users) {
    $ou = Get-DeptOU $u.Department
    if (-not (Get-ADUser -Filter "SamAccountName -eq '$($u.SamAccountName)'")) {
        New-ADUser -Name "$($u.FirstName) $($u.LastName)" `
            -GivenName $u.FirstName -Surname $u.LastName `
            -SamAccountName $u.SamAccountName `
            -UserPrincipalName "$($u.SamAccountName)@$($Lab.DomainName)" `
            -DisplayName "$($u.FirstName) $($u.LastName)" `
            -Title $u.Title -Department $u.Department -Company 'CORP' `
            -Path $ou -AccountPassword $initial -ChangePasswordAtLogon $true -Enabled $true
        $created++
    }
    Add-ADGroupMember (Get-GlobalGroup $u.Department) -Members $u.SamAccountName
    if ($u.Title -eq 'Help Desk Technician') { Add-ADGroupMember 'GG-HelpDesk' -Members $u.SamAccountName }
}
Write-Host "  Created $created new users"

# Each department's manager (title ends in "Manager") is set as everyone else's manager
foreach ($d in $Lab.Departments) {
    $mgr = $users | Where-Object { $_.Department -eq $d -and $_.Title -like '*Manager' } | Select-Object -First 1
    if ($mgr) {
        $users | Where-Object { $_.Department -eq $d -and $_.SamAccountName -ne $mgr.SamAccountName } |
            ForEach-Object { Set-ADUser $_.SamAccountName -Manager $mgr.SamAccountName }
    }
}

# --- Delegation ------------------------------------------------------------
# Help desk can reset passwords, force a change at next logon, and unlock accounts
# on user objects under OU=Users, and nothing else. No Domain Admin needed for tier 1 work.
Write-Host 'Delegating password reset and unlock to GG-HelpDesk'
$hd = "$($Lab.NetBIOSName)\GG-HelpDesk"
dsacls $Lab.UsersOU /I:S /G "${hd}:CA;Reset Password;user" | Out-Null
dsacls $Lab.UsersOU /I:S /G "${hd}:RPWP;pwdLastSet;user"   | Out-Null
dsacls $Lab.UsersOU /I:S /G "${hd}:RPWP;lockoutTime;user"  | Out-Null

Write-Host 'Done. Next: run 05-Password-Policies.ps1'
