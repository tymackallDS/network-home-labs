<#
.SYNOPSIS
  Step 6: one share per department. The share lets any signed-in user through;
  NTFS permissions decide who actually gets in (only that department's DL- group).
#>
. "$PSScriptRoot\Lab-Config.ps1"
$ErrorActionPreference = 'Stop'

foreach ($d in $Lab.Departments) {
    $path = Join-Path $Lab.ShareRoot $d
    New-Item -ItemType Directory -Path $path -Force | Out-Null

    # NTFS: turn off inherited permissions, then grant only what's needed
    $group = "$($Lab.NetBIOSName)\$(Get-ShareGroup $d)"
    icacls $path /inheritance:r /grant:r `
        'NT AUTHORITY\SYSTEM:(OI)(CI)F' `
        'BUILTIN\Administrators:(OI)(CI)F' `
        "${group}:(OI)(CI)M" | Out-Null

    if (-not (Get-SmbShare -Name $d -ErrorAction SilentlyContinue)) {
        # Access-based enumeration hides folders a user can't open
        New-SmbShare -Name $d -Path $path -ChangeAccess 'Authenticated Users' `
            -FolderEnumerationMode AccessBased -Description "$d department share" | Out-Null
    }
    Set-Content -Path (Join-Path $path 'README.txt') -Value "$d department share. Only $d staff can open this folder."
    Write-Host "  \\$($Lab.DCName)\$d  ->  $path  (Modify: $group)"
}
Write-Host 'Next: run 07-Group-Policy.ps1'
