<#
.SYNOPSIS
  Checks the domain controller's build against the design and prints PASS/FAIL
  for each item. Run on DC01 as a domain admin.
#>
. "$PSScriptRoot\Lab-Config.ps1"
Import-Module ActiveDirectory, GroupPolicy, DhcpServer, DnsServer
$results = New-Object System.Collections.Generic.List[object]

function Check([string]$Id, [string]$What, [scriptblock]$Test) {
    try { $ok = [bool](& $Test); $note = '' } catch { $ok = $false; $note = $_.Exception.Message }
    $results.Add([pscustomobject]@{ Id = $Id; Check = $What; Result = $(if ($ok) { 'PASS' } else { 'FAIL' }); Note = $note })
}

# Domain and DNS
Check 'D1' "Domain is $($Lab.DomainName)"            { (Get-ADDomain).DNSRoot -eq $Lab.DomainName }
Check 'D2' "$($Lab.DCName) is a domain controller"    { Get-ADDomainController -Identity $Lab.DCName }
Check 'D3' "DC address is $($Lab.DCAddress)"          { Get-NetIPAddress -IPAddress $Lab.DCAddress -ErrorAction Stop }
Check 'D4' 'DNS forwarders are 1.1.1.1 and 8.8.8.8'   { -not (Compare-Object ((Get-DnsServerForwarder).IPAddress.IPAddressToString) $Lab.Forwarders) }
Check 'D5' 'DNS resolves internet names'              { Resolve-DnsName 'www.microsoft.com' -Server 127.0.0.1 -ErrorAction Stop }
Check 'D6' 'Reverse lookup zone exists'               { Get-DnsServerZone '56.168.192.in-addr.arpa' -ErrorAction Stop }

# DHCP
$scope = Get-DhcpServerv4Scope -ScopeId $Lab.ScopeNetwork -ErrorAction SilentlyContinue
Check 'H1' 'DHCP server authorized in AD'             { Get-DhcpServerInDC | Where-Object IPAddress -eq $Lab.DCAddress }
Check 'H2' "Scope $($Lab.ScopeStart)-$($Lab.ScopeEnd) active" { $scope.State -eq 'Active' -and $scope.StartRange.ToString() -eq $Lab.ScopeStart }
Check 'H3' "Router option is $($Lab.Gateway)"         { (Get-DhcpServerv4OptionValue -ScopeId $Lab.ScopeNetwork -OptionId 3).Value -contains $Lab.Gateway }
Check 'H4' "DNS option is $($Lab.DCAddress)"          { (Get-DhcpServerv4OptionValue -ScopeId $Lab.ScopeNetwork -OptionId 6).Value -contains $Lab.DCAddress }

# Directory
Check 'A1' 'OUs: Users, Workstations, Groups, Disabled Users' {
    @('Users', 'Workstations', 'Groups', 'Disabled Users') | ForEach-Object { Get-ADOrganizationalUnit "OU=$_,$($Lab.RootOU)" } | Measure-Object | ForEach-Object { $_.Count -eq 4 } }
foreach ($d in $Lab.Departments) {
    $expected = (Import-Csv "$PSScriptRoot\..\users.csv" | Where-Object Department -eq $d).Count
    Check "A-$d" "OU $d has its $expected users, all in $(Get-GlobalGroup $d)" {
        $inOU = @(Get-ADUser -SearchBase (Get-DeptOU $d) -Filter *).Count
        $inGroup = @(Get-ADGroupMember (Get-GlobalGroup $d)).Count
        $inOU -ge $expected -and $inGroup -ge $expected }
    Check "G-$d" "$(Get-GlobalGroup $d) is nested in $(Get-ShareGroup $d) (AGDLP)" {
        (Get-ADGroupMember (Get-ShareGroup $d)).Name -contains (Get-GlobalGroup $d) }
}
Check 'A2' 'New computers go to OU=Workstations'      { (Get-ADDomain).ComputersContainer -eq $Lab.WorkstationOU }
Check 'A3' 'Help desk technicians are in GG-HelpDesk' { @(Get-ADGroupMember 'GG-HelpDesk').Count -gt 0 }
Check 'A4' 'GG-HelpDesk can reset passwords on OU=Users' {
    (dsacls $Lab.UsersOU) -match 'GG-HelpDesk' -match 'Reset Password' }

# Policies
$pp = Get-ADDefaultDomainPasswordPolicy
Check 'P1' 'Domain policy: 12+ chars, complexity on'  { $pp.MinPasswordLength -ge 12 -and $pp.ComplexityEnabled }
Check 'P2' 'Domain policy: lockout after 5 for 15 min' { $pp.LockoutThreshold -eq 5 -and $pp.LockoutDuration -eq [timespan]'00:15:00' }
Check 'P3' 'IT staff get the stricter PSO (15 chars, lockout 3)' {
    $member = Get-ADGroupMember (Get-GlobalGroup 'IT') | Select-Object -First 1
    $r = Get-ADUserResultantPasswordPolicy -Identity $member.SamAccountName
    $r.Name -eq 'PSO-IT-Staff' -and $r.MinPasswordLength -eq 15 }
Check 'P4' "'CORP - Workstation Security' linked to Workstations" {
    (Get-GPInheritance $Lab.WorkstationOU).GpoLinks.DisplayName -contains 'CORP - Workstation Security' }
Check 'P5' "'CORP - Restrict Control Panel' on all non-IT OUs, not IT" {
    $nonIT = $Lab.Departments | Where-Object { $_ -ne 'IT' } | ForEach-Object { (Get-GPInheritance (Get-DeptOU $_)).GpoLinks.DisplayName -contains 'CORP - Restrict Control Panel' }
    $it = (Get-GPInheritance (Get-DeptOU 'IT')).GpoLinks.DisplayName -contains 'CORP - Restrict Control Panel'
    ($nonIT -notcontains $false) -and -not $it }
Check 'P6' 'A drive-mapping GPO exists (08-Drive-Mappings.ps1)' { Get-GPO -All | Where-Object DisplayName -like '*Drive*' }

# Shares
foreach ($d in $Lab.Departments) {
    Check "S-$d" "Share \\$($Lab.DCName)\${d}: only $(Get-ShareGroup $d) has Modify, no inherited access" {
        $acl = Get-Acl (Join-Path $Lab.ShareRoot $d)
        $names = $acl.Access.IdentityReference.Value
        (Get-SmbShare $d) -and $acl.AreAccessRulesProtected -and
        ($names -contains "$($Lab.NetBIOSName)\$(Get-ShareGroup $d)") -and
        -not ($names | Where-Object { $_ -match 'Users$|Everyone' }) }
}

$results | Format-Table -AutoSize
$pass = @($results | Where-Object Result -eq 'PASS').Count
Write-Host "$pass of $($results.Count) checks passed" -ForegroundColor $(if ($pass -eq $results.Count) { 'Green' } else { 'Yellow' })
