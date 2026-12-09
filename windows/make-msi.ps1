# Baut dist\OpenDock-<Version>-windows-x64.msi (Installer für alle Benutzer, nach „Programme“).
# Voraussetzungen: wie bundle.ps1 sowie das WiX Toolset 5:
#   dotnet tool install --global wix --version 5.0.2
#   wix extension add -g WixToolset.UI.wixext/5.0.2
# Aufruf aus dem Projektordner:  powershell -ExecutionPolicy Bypass -File windows\make-msi.ps1 [Version]
param([string]$Version = "0.2.1", [string]$Wix = "wix", [string]$Platform = "x64")
$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
$Dist = Join-Path $Root "dist\OpenDock-windows-$Platform"

# 1. Programmordner (wie das ZIP, ohne Gerätewerkzeuge)
& "$PSScriptRoot\bundle.ps1" -Platform $Platform
if ($LASTEXITCODE -ne 0) { throw "bundle.ps1 ist fehlgeschlagen" }

# 2. Lizenztext als RTF für die Lizenzseite des Installers
function ConvertTo-Rtf([string]$Text) {
    $sb = New-Object Text.StringBuilder '{\rtf1\ansi\deff0{\fonttbl{\f0 Segoe UI;}}\f0\fs20 '
    foreach ($ch in $Text.ToCharArray()) {
        if ($ch -eq "`n") { [void]$sb.Append('\par ') }
        elseif ($ch -eq "`r") { }
        elseif ($ch -eq '\' -or $ch -eq '{' -or $ch -eq '}') { [void]$sb.Append('\' + $ch) }
        elseif ([int]$ch -gt 127) { [void]$sb.Append('\u' + [int]$ch + '?') }
        else { [void]$sb.Append($ch) }
    }
    [void]$sb.Append('}')
    $sb.ToString()
}
$Rtf = Join-Path $env:TEMP "opendock-license.rtf"
[IO.File]::WriteAllText($Rtf, (ConvertTo-Rtf ([IO.File]::ReadAllText("$Root\LICENSE"))), [Text.Encoding]::ASCII)

# 3. MSI
$Msi = Join-Path $Root "dist\OpenDock-$Version-windows-x64.msi"
Remove-Item $Msi -ErrorAction SilentlyContinue
& $Wix build "$PSScriptRoot\installer\OpenDock.wxs" -arch x64 -ext WixToolset.UI.wixext -culture de-DE `
    -d Version=$Version -d SourceDir=$Dist -d LicenseRtf=$Rtf -o $Msi
if ($LASTEXITCODE -ne 0) { throw "wix build ist fehlgeschlagen ($LASTEXITCODE)" }
Remove-Item $Rtf

$hash = (Get-FileHash $Msi -Algorithm SHA256).Hash.ToLower()
"$hash  $(Split-Path $Msi -Leaf)" | Set-Content "$Root\dist\SHA256SUMS-$Version-msi.txt" -Encoding ascii
Write-Host "Fertig: $Msi"
