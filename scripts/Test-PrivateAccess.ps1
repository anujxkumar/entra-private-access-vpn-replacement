<#
.SYNOPSIS
    Client-side checks for Microsoft Entra Private Access (read-only).

.DESCRIPTION
    Shows the Global Secure Access client service state, the NRPT rules the client created for
    Private DNS, how the FQDN and short name resolve, whether the ports answer, the domain
    controller found by DC locator, and the user's Kerberos tickets.

.EXAMPLE
    .\Test-PrivateAccess.ps1 -Fqdn 'fs01.corp.example.com' -ShortName 'fs01' -Domain 'corp.example.com' -Ports 445
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Fqdn,
    [string] $ShortName,
    [string] $Domain,
    [int[]] $Ports = @(445)
)

Write-Host '== Global Secure Access client services' -ForegroundColor Cyan
Get-Service | Where-Object { $_.DisplayName -like 'Global Secure Access*' } |
    Select-Object DisplayName, Status | Format-Table -AutoSize

Write-Host '== NRPT rules (Private DNS suffixes appear here)' -ForegroundColor Cyan
Get-DnsClientNrptPolicy -ErrorAction SilentlyContinue | Select-Object Namespace, NameServers, DirectAccessEnabled | Format-Table -AutoSize

Write-Host '== Name resolution' -ForegroundColor Cyan
foreach ($n in @($Fqdn, $ShortName) | Where-Object { $_ }) {
    try {
        $r = Resolve-DnsName $n -ErrorAction Stop | Where-Object { $_.IPAddress }
        "{0,-35} -> {1}" -f $n, (($r.IPAddress) -join ', ')
    } catch { "{0,-35} -> NOT RESOLVED ({1})" -f $n, $_.Exception.Message }
}
'Note: with Private Access the client returns a synthetic IP for tunnelled names; that is expected.'

Write-Host '== Ports' -ForegroundColor Cyan
foreach ($p in $Ports) {
    $t = Test-NetConnection -ComputerName $Fqdn -Port $p -WarningAction SilentlyContinue
    "{0}:{1} -> {2}" -f $Fqdn, $p, $t.TcpTestSucceeded
}

if ($Domain) {
    Write-Host '== Domain controller locator' -ForegroundColor Cyan
    nltest /dsgetdc:$Domain /force 2>&1
    Write-Host '== Kerberos tickets' -ForegroundColor Cyan
    klist 2>&1 | Select-String 'Server:' | Select-Object -First 15 | ForEach-Object { $_.Line.Trim() }
}

Write-Host '== Recent Group Policy errors (if domain joined)' -ForegroundColor Cyan
Get-WinEvent -LogName 'Microsoft-Windows-GroupPolicy/Operational' -MaxEvents 200 -ErrorAction SilentlyContinue |
    Where-Object { $_.LevelDisplayName -in 'Error','Warning' } | Select-Object -First 5 TimeCreated, Id, Message |
    Format-List
