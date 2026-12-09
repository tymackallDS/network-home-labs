<#
.SYNOPSIS
  Step 7: Group Policy.
    CORP - Workstation Security   (linked to OU=Workstations)
        - lock the screen after 15 minutes idle
        - logon banner (authorized use only)
    CORP - Restrict Control Panel (linked to every department OU except IT)
        - non-IT staff can't open Control Panel or Settings
  The S: drive mapping is a Group Policy Preference, which the GroupPolicy module can't
  create, so 08-Drive-Mappings.ps1 writes its settings file directly (or build it by hand,
  WALKTHROUGH.md Part 7).
#>
. "$PSScriptRoot\Lab-Config.ps1"
$ErrorActionPreference = 'Stop'
Import-Module GroupPolicy

function Get-OrCreateGpo([string]$Name, [string]$Comment) {
    $gpo = Get-GPO -Name $Name -ErrorAction SilentlyContinue
    if (-not $gpo) { $gpo = New-GPO -Name $Name -Comment $Comment }
    $gpo
}
function Set-LinkIfMissing([string]$GpoName, [string]$Target) {
    $links = (Get-GPInheritance -Target $Target).GpoLinks.DisplayName
    if ($links -notcontains $GpoName) { New-GPLink -Name $GpoName -Target $Target | Out-Null }
}

# --- Workstation security (computer settings) ------------------------------
$ws = 'CORP - Workstation Security'
Get-OrCreateGpo $ws 'Screen lock and logon banner for domain workstations' | Out-Null
$sys = 'HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\System'
Set-GPRegistryValue -Name $ws -Key $sys -ValueName 'InactivityTimeoutSecs' -Type DWord  -Value 900 | Out-Null
Set-GPRegistryValue -Name $ws -Key $sys -ValueName 'LegalNoticeCaption'    -Type String -Value 'CORP - Authorized use only' | Out-Null
Set-GPRegistryValue -Name $ws -Key $sys -ValueName 'LegalNoticeText'       -Type String `
    -Value 'This system is for authorized CORP users only. Activity may be monitored and logged.' | Out-Null
Set-LinkIfMissing $ws $Lab.WorkstationOU

# --- Control Panel restriction (user settings) -----------------------------
$cp = 'CORP - Restrict Control Panel'
Get-OrCreateGpo $cp 'Blocks Control Panel and Settings for non-IT staff' | Out-Null
Set-GPRegistryValue -Name $cp -Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer' `
    -ValueName 'NoControlPanel' -Type DWord -Value 1 | Out-Null
foreach ($d in ($Lab.Departments | Where-Object { $_ -ne 'IT' })) {
    Set-LinkIfMissing $cp (Get-DeptOU $d)
}

Get-GPO -All | Where-Object DisplayName -like 'CORP*' | Format-Table DisplayName, GpoStatus, ModificationTime
Write-Host 'Next: 08-Drive-Mappings.ps1 creates the S: drive mapping GPO (or build it by hand, WALKTHROUGH.md Part 7).'
