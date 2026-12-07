<#
.SYNOPSIS
  Step 5: domain password and lockout policy, plus a stricter fine-grained
  policy for IT staff (who hold more access).
#>
. "$PSScriptRoot\Lab-Config.ps1"
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

# Everyone: 12+ characters, complexity, lock out after 5 bad tries for 15 minutes
Set-ADDefaultDomainPasswordPolicy -Identity $Lab.DomainName `
    -MinPasswordLength 12 -ComplexityEnabled $true -PasswordHistoryCount 12 `
    -MaxPasswordAge 90.00:00:00 -MinPasswordAge 1.00:00:00 `
    -LockoutThreshold 5 -LockoutDuration 00:15:00 -LockoutObservationWindow 00:15:00

# IT staff: 15+ characters, 60-day expiry, lock out after 3 bad tries
$pso = 'PSO-IT-Staff'
if (-not (Get-ADFineGrainedPasswordPolicy -Filter "Name -eq '$pso'")) {
    New-ADFineGrainedPasswordPolicy -Name $pso -Precedence 10 `
        -MinPasswordLength 15 -ComplexityEnabled $true -PasswordHistoryCount 24 `
        -MaxPasswordAge 60.00:00:00 -MinPasswordAge 1.00:00:00 `
        -LockoutThreshold 3 -LockoutDuration 00:30:00 -LockoutObservationWindow 00:30:00 `
        -ReversibleEncryptionEnabled $false
}
Add-ADFineGrainedPasswordPolicySubject -Identity $pso -Subjects (Get-GlobalGroup 'IT')

Get-ADDefaultDomainPasswordPolicy | Format-List MinPasswordLength, LockoutThreshold, LockoutDuration, MaxPasswordAge
Get-ADFineGrainedPasswordPolicy $pso | Format-List Name, AppliesTo, MinPasswordLength, LockoutThreshold
Write-Host 'Next: run 06-File-Shares.ps1'
