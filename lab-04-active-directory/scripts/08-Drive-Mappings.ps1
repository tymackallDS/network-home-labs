<#
.SYNOPSIS
  Step 8: "CORP - Drive Mappings" GPO, linked to OU=Users. Maps S: to the user's
  department share using Group Policy Preferences with item-level targeting by
  security group (one GPO serves all five departments).

  This is what you'd build by hand in the Group Policy editor (User Configuration >
  Preferences > Windows Settings > Drive Maps). PowerShell has no cmdlet for
  Preferences, so the script writes the same Drives.xml the editor writes and
  registers the Drive Maps extension on the GPO.
#>
. "$PSScriptRoot\Lab-Config.ps1"
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory, GroupPolicy

$name = 'CORP - Drive Mappings'
$gpo = Get-GPO -Name $name -ErrorAction SilentlyContinue
if (-not $gpo) { $gpo = New-GPO -Name $name -Comment 'S: drive to each department share, targeted by GG- group' }
$links = (Get-GPInheritance -Target $Lab.UsersOU).GpoLinks.DisplayName
if ($links -notcontains $name) { New-GPLink -Name $name -Target $Lab.UsersOU | Out-Null }

$guid = "{$($gpo.Id.ToString().ToUpper())}"
$gpoPath = "\\$($Lab.DomainName)\SYSVOL\$($Lab.DomainName)\Policies\$guid"
$drivesDir = Join-Path $gpoPath 'User\Preferences\Drives'
New-Item -ItemType Directory -Path $drivesDir -Force | Out-Null

# One Drive item per department, each targeted to that department's global group
$stamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
$items = foreach ($d in $Lab.Departments) {
    $group = Get-ADGroup (Get-GlobalGroup $d)
    $uid = "{$([guid]::NewGuid().ToString().ToUpper())}"
@"
  <Drive clsid="{935D1B74-9CB8-4e3c-9914-7DD559B7A417}" name="S:" status="S:" image="2" changed="$stamp" uid="$uid" bypassErrors="1">
    <Properties action="U" thisDrive="NOCHANGE" allDrives="NOCHANGE" userName="" path="\\$($Lab.DCName)\$d" label="$d" persistent="1" useLetter="1" letter="$($Lab.DriveLetter)"/>
    <Filters>
      <FilterGroup bool="AND" not="0" name="$($Lab.NetBIOSName)\$($group.Name)" sid="$($group.SID.Value)" userContext="1" primaryGroup="0" localGroup="0"/>
    </Filters>
  </Drive>
"@
}
$xml = "<?xml version=`"1.0`" encoding=`"utf-8`"?>`r`n<Drives clsid=`"{8FDDCC1A-0C3C-43cd-A6B4-71A6DF20DA8C}`">`r`n$($items -join "`r`n")`r`n</Drives>`r`n"
[System.IO.File]::WriteAllText((Join-Path $drivesDir 'Drives.xml'), $xml, (New-Object System.Text.UTF8Encoding($true)))

# Tell clients this GPO has Drive Maps preferences, and bump the user-side version
# so they notice the change (user version lives in the top 16 bits).
$ad = [ADSI]"LDAP://CN=$guid,CN=Policies,CN=System,$($Lab.DomainDN)"
$ad.Put('gPCUserExtensionNames', '[{00000000-0000-0000-0000-000000000000}{2EA1A81B-48E5-45E9-8BB7-A6E3AC170006}][{5794DAFD-BE60-433F-88A2-1A31939AC01F}{2EA1A81B-48E5-45E9-8BB7-A6E3AC170006}]')
$version = [int]$ad.Get('versionNumber') + 65536
$ad.Put('versionNumber', $version)
$ad.SetInfo()

$gptIni = Join-Path $gpoPath 'GPT.INI'
Set-Content -Path $gptIni -Value "[General]`r`nVersion=$version" -Encoding ASCII

Write-Host "Created '$name' with S: mappings for $($Lab.Departments -join ', ') (GPO version $version)."
Write-Host 'Check it in Group Policy Management: Edit > User Configuration > Preferences > Windows Settings > Drive Maps.'
