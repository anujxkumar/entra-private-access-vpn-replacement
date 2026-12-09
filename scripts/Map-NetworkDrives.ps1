<#
.SYNOPSIS
    Maps network drives by FQDN for the signed-in user and writes an Intune detection file.

.DESCRIPTION
    Intended for an Intune Win32 app with Install behavior = User, for Entra-joined devices that
    don't get Group Policy. Existing mappings on the same letters are replaced. A detection file
    is written to %LOCALAPPDATA%\DriveMap\<Version>.tag so Intune can detect the app per user.

.PARAMETER Drive
    One or more 'Letter=UNC' pairs, e.g. 'S=\\fs01.corp.example.com\data\shared'

.PARAMETER Version
    Detection tag; bump it when the mapping list changes. Default 1.0

.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File .\Map-NetworkDrives.ps1 -Drive 'S=\\fs01.corp.example.com\data\shared','P=\\fs01.corp.example.com\projects'

.NOTES
    Detection rule (Intune): File  %LOCALAPPDATA%\DriveMap  file 1.0.tag  exists.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string[]] $Drive,
    [string] $Version = '1.0'
)

$logDir = Join-Path $env:LOCALAPPDATA 'DriveMap'
New-Item -ItemType Directory -Path $logDir -Force | Out-Null
$log = Join-Path $logDir 'DriveMap.log'
function Log($m) { "$(Get-Date -Format s) $m" | Add-Content $log }

# powershell.exe -File passes "a","b" as one string "a,b": split it back into pairs
$Drive = $Drive | ForEach-Object { $_ -split ',' } | Where-Object { $_.Trim() }

$failed = 0
foreach ($pair in $Drive) {
    $letter, $unc = $pair -split '=', 2
    $letter = $letter.Trim().TrimEnd(':').ToUpper()
    if (-not $unc) { Log "Skipped malformed entry '$pair'"; continue }

    # remove an existing mapping on that letter
    if (Get-PSDrive -Name $letter -ErrorAction SilentlyContinue) {
        net use "$($letter):" /delete /y 2>&1 | Out-Null
    }

    $out = net use "$($letter):" $unc /persistent:yes 2>&1
    if ($LASTEXITCODE -eq 0) { Log "Mapped $($letter): -> $unc" }
    else { Log "FAILED $($letter): -> $unc : $out"; $failed++ }
}

# write the detection tag even if a share is unreachable right now (persistent mappings reconnect later)
Get-ChildItem $logDir -Filter *.tag -ErrorAction SilentlyContinue | Remove-Item -Force
New-Item -ItemType File -Path (Join-Path $logDir "$Version.tag") -Force | Out-Null
Log "Done. Failures: $failed"
exit 0
