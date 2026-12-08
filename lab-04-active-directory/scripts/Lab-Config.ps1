# Shared settings for every Lab 4 script. Dot-source it:  . "$PSScriptRoot\Lab-Config.ps1"

$Lab = @{
    DomainName   = 'corp.mackall.lab'
    NetBIOSName  = 'CORP'
    DomainDN     = 'DC=corp,DC=mackall,DC=lab'

    DCName       = 'DC01'
    DCAddress    = '192.168.56.10'
    PrefixLength = 24
    Gateway      = '192.168.56.101'      # OPNsense LAN interface (Lab 2)
    Forwarders   = @('1.1.1.1', '8.8.8.8')

    ScopeName    = 'CORP-LAN'
    ScopeNetwork = '192.168.56.0'
    ScopeStart   = '192.168.56.150'
    ScopeEnd     = '192.168.56.199'
    ScopeMask    = '255.255.255.0'

    Departments  = @('IT', 'HR', 'Finance', 'Sales', 'Operations')
    ShareRoot    = 'C:\Shares'
    DriveLetter  = 'S'
}

# OU layout
$Lab.RootOU        = "OU=CORP,$($Lab.DomainDN)"
$Lab.UsersOU       = "OU=Users,$($Lab.RootOU)"
$Lab.WorkstationOU = "OU=Workstations,$($Lab.RootOU)"
$Lab.GroupsOU      = "OU=Groups,$($Lab.RootOU)"
$Lab.DisabledOU    = "OU=Disabled Users,$($Lab.RootOU)"

# Run a script automatically at the next administrator logon (used to chain the build across reboots)
function Set-NextStep([string]$Script) {
    $cmd = "powershell.exe -NoExit -ExecutionPolicy Bypass -File `"$PSScriptRoot\$Script`""
    New-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce' -Name 'Lab4NextStep' -Value $cmd -PropertyType String -Force | Out-Null
    Write-Host "After the restart and sign-in, $Script starts by itself."
}

function Get-DeptOU([string]$Department) { "OU=$Department,$($Lab.UsersOU)" }

# Group naming (AGDLP): users go in Global groups (GG-), Global groups go in
# Domain Local groups (DL-), and permissions are granted only to DL- groups.
function Get-GlobalGroup([string]$Department) { "GG-$Department" }
function Get-ShareGroup([string]$Department)  { "DL-Share-$Department-Modify" }
