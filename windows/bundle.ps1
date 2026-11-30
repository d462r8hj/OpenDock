# Baut den Windows-Ordner/ZIP: WinUI-Oberfläche + Kern + Gerätewerkzeuge + Lizenzen + Quelltexte.
# Voraussetzungen: Rust (MSVC), .NET 8 SDK mit Windows App SDK, Internetzugang.
# Aufruf aus dem Projektordner:  powershell -ExecutionPolicy Bypass -File windows\bundle.ps1
param(
    # Fertige Windows-Builds der libimobiledevice-Werkzeuge (ZIP mit idevice_id.exe, idevicebackup2.exe, … und DLLs).
    # Standard: die Builds des Projekts libimobiledevice-win32. Bei Bedarf eine andere Adresse angeben.
    [string]$ToolsZip = "https://github.com/libimobiledevice-win32/imobiledevice-net/releases/latest/download/libimobiledevice.1.2.1-r1122-win-x64.zip",
    [string]$Platform = "x64"
)
$ErrorActionPreference = "Stop"
$Root = Resolve-Path "$PSScriptRoot\.."
$Dist = Join-Path $Root "dist\OpenDock-windows-$Platform"
Remove-Item -Recurse -Force $Dist -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force "$Dist\tools", "$Dist\licenses", "$Dist\sources" | Out-Null

Write-Host "1/5 Kern bauen"
Push-Location $Root
cargo build --release
Copy-Item "target\release\opendock.exe" $Dist
Pop-Location

Write-Host "2/5 WinUI-Oberfläche veröffentlichen"
dotnet publish "$PSScriptRoot\OpenDock\OpenDock.csproj" -c Release -r "win-$($Platform.ToLower())" -p:Platform=$Platform -o $Dist

Write-Host "3/5 Gerätewerkzeuge übernehmen"
$zip = Join-Path $env:TEMP "opendock-tools.zip"
Invoke-WebRequest $ToolsZip -OutFile $zip
$tmp = Join-Path $env:TEMP "opendock-tools"
Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
Expand-Archive $zip $tmp
Get-ChildItem $tmp -Recurse -Include *.exe, *.dll | Copy-Item -Destination "$Dist\tools"
Get-ChildItem $tmp -Recurse -Include COPYING*, LICENSE*, *.txt | Copy-Item -Destination "$Dist\licenses" -ErrorAction SilentlyContinue

Write-Host "4/5 Lizenzen und Quelltexte"
Copy-Item "$Root\LICENSE", "$Root\THIRD_PARTY_LICENSES.md" $Dist
foreach ($p in "libplist", "libimobiledevice-glue", "libusbmuxd", "libimobiledevice", "ideviceinstaller") {
    try { Invoke-WebRequest "https://github.com/libimobiledevice/$p/archive/refs/heads/master.zip" -OutFile "$Dist\sources\$p-master.zip" }
    catch { Write-Warning "Quelltext für $p bitte manuell ergänzen" }
}
"Quelltexte der mitgelieferten Werkzeuge. Die exakt verwendeten Versionen stehen im Werkzeug-Archiv: $ToolsZip" |
    Set-Content "$Dist\sources\README.txt" -Encoding UTF8
"Der Apple-USB-Treiber ist nicht enthalten (nicht frei verteilbar). Bitte die App ""Apple-Geräte"" aus dem Microsoft Store oder iTunes installieren." |
    Set-Content "$Dist\HINWEIS-USB-TREIBER.txt" -Encoding UTF8

Write-Host "5/5 ZIP"
Compress-Archive -Force "$Dist\*" "$Dist.zip"
Write-Host "Fertig: $Dist.zip  (OpenDockUI.exe oder opendock.exe starten)"
