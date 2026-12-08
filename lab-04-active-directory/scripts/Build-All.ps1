<#
.SYNOPSIS
  Runs steps 3-7 in order, then Test-DC.ps1, and saves everything to C:\Lab4\build-log.txt.
  Starts by itself after the domain controller's first sign-in (set by 02-Promote-DC.ps1),
  or run it by hand as CORP\Administrator.
#>
$ErrorActionPreference = 'Stop'
Start-Transcript -Path "$PSScriptRoot\..\build-log.txt" -Append | Out-Null
try {
    # AD Web Services must be up before the AD cmdlets work; it can lag after first boot
    Write-Host 'Waiting for Active Directory to be ready...'
    $tries = 0
    while ($true) {
        try { Import-Module ActiveDirectory; Get-ADDomain | Out-Null; break }
        catch { $tries++; if ($tries -gt 30) { throw }; Start-Sleep 10 }
    }
    foreach ($step in '03-Configure-DNS-DHCP.ps1', '04-Build-Directory.ps1', '05-Password-Policies.ps1',
                      '06-File-Shares.ps1', '07-Group-Policy.ps1', '08-Drive-Mappings.ps1') {
        Write-Host "`n===== $step =====" -ForegroundColor Cyan
        & "$PSScriptRoot\$step"
    }
    Write-Host "`n===== Test-DC.ps1 =====" -ForegroundColor Cyan
    & "$PSScriptRoot\Test-DC.ps1"
    Write-Host "`nBuild finished. Next: join CLIENT01 to the domain (CLIENT-JOIN on the Lab4 disc)." -ForegroundColor Green
}
catch {
    Write-Host "`nSTOPPED: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "At: $($_.InvocationInfo.ScriptName) line $($_.InvocationInfo.ScriptLineNumber)"
}
finally { Stop-Transcript | Out-Null }
