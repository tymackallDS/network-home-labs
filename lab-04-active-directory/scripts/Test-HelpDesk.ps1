<#
.SYNOPSIS
  Run on DC01 as an administrator. Acts as a help desk technician (CORP\crogers,
  a member of GG-HelpDesk) and checks the delegation does what the design says:
  unlock and password reset work, adding someone to an IT group does not.
  Every change is made with the technician's credentials, not the admin's.
#>
Import-Module ActiveDirectory
$ErrorActionPreference = 'Stop'
$Tech = 'CORP\crogers'; $Locked = @('alewis', 'eadams'); $ResetUser = 'eadams'; $Group = 'GG-IT'
$log = 'C:\Lab4\helpdesk-test.txt'
New-Item -ItemType Directory C:\Lab4 -Force | Out-Null
Start-Transcript $log -Force | Out-Null

$results = New-Object System.Collections.Generic.List[object]
function Add-Result($Id, $Check, $Ok, $Note = '') {
    $results.Add([pscustomobject]@{ Id = $Id; Check = $Check; Result = $(if ($Ok) { 'PASS' } else { 'FAIL' }); Note = $Note })
}

$cred = Get-Credential $Tech -Message 'Help desk technician password'
Write-Host "`nActing as $Tech`n"

# H1-H2: unlock (delegated: write lockoutTime on OU=Users)
$i = 1
foreach ($u in $Locked) {
    $before = (Get-ADUser $u -Properties LockedOut).LockedOut
    try {
        Unlock-ADAccount $u -Credential $cred
        $after = (Get-ADUser $u -Properties LockedOut).LockedOut
        Add-Result "H$i" "Help desk unlocks $u" (-not $after) "locked before: $before, after: $after"
    } catch { Add-Result "H$i" "Help desk unlocks $u" $false $_.Exception.Message }
    $i++
}

# H3-H4: password reset and force change at next logon (delegated: Reset Password, pwdLastSet)
try {
    $new = Read-Host "New temporary password for $ResetUser" -AsSecureString
    Set-ADAccountPassword $ResetUser -Reset -NewPassword $new -Credential $cred
    Add-Result 'H3' "Help desk resets $ResetUser's password" $true
} catch { Add-Result 'H3' "Help desk resets $ResetUser's password" $false $_.Exception.Message }
try {
    Set-ADUser $ResetUser -ChangePasswordAtLogon $true -Credential $cred
    Add-Result 'H4' "Help desk forces a password change at next logon" $true
} catch { Add-Result 'H4' "Help desk forces a password change at next logon" $false $_.Exception.Message }

# H5: privilege escalation must fail (no rights on groups)
$denied = $false; $note = ''
try { Add-ADGroupMember $Group -Members $ResetUser -Credential $cred; $note = 'the change was allowed' }
catch { $denied = $true; $note = $_.Exception.Message }
$isMember = @(Get-ADGroupMember $Group | Where-Object SamAccountName -eq $ResetUser).Count -gt 0
if ($isMember -and -not $denied) { Remove-ADGroupMember $Group -Members $ResetUser -Confirm:$false }  # undo if the test failed
Add-Result 'H5' "Help desk is denied adding $ResetUser to $Group" ($denied -and -not $isMember) $note

$results | Format-Table -AutoSize -Wrap
$pass = @($results | Where-Object Result -eq 'PASS').Count
Write-Host "$pass of $($results.Count) checks passed" -ForegroundColor $(if ($pass -eq $results.Count) { 'Green' } else { 'Yellow' })
Stop-Transcript | Out-Null
Write-Host "Saved to $log"
