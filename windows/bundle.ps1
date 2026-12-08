# Baut den Windows-Ordner/ZIP: WinUI-Oberfläche + Kern + Lizenzen, auf Wunsch mit Gerätewerkzeugen.
# Voraussetzungen: Rust (MSVC), .NET 8 SDK, Internetzugang (NuGet, crates.io).
# Aufruf aus dem Projektordner:  powershell -ExecutionPolicy Bypass -File windows\bundle.ps1
param(
    # Optional: Windows-Builds der libimobiledevice-Werkzeuge (Adresse eines ZIP mit idevice_id.exe,
    # idevicebackup2.exe, … und DLLs). Ohne Angabe enthält das Paket keine fremden Programme.
    [string]$ToolsZip = "",
    [string]$Platform = "x64"
)
$ErrorActionPreference = "Stop"
$Root = Resolve-Path "$PSScriptRoot\.."
$Dist = Join-Path $Root "dist\OpenDock-windows-$Platform"
Remove-Item -Recurse -Force $Dist, "$Dist.zip" -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force "$Dist\tools" | Out-Null

Write-Host "1/4 Kern bauen"
Push-Location $Root
$env:RUSTFLAGS = "-C target-feature=+crt-static"   # läuft ohne installierte VC++-Laufzeit
cargo build --release
$code = $LASTEXITCODE
$env:RUSTFLAGS = $null
Pop-Location
if ($code -ne 0) { throw "cargo build ist fehlgeschlagen ($code)" }
Copy-Item "$Root\target\release\opendock.exe" $Dist

Write-Host "2/4 WinUI-Oberfläche veröffentlichen"
dotnet publish "$PSScriptRoot\OpenDock\OpenDock.csproj" -c Release -r "win-$($Platform.ToLower())" -p:Platform=$Platform -o $Dist
if ($LASTEXITCODE -ne 0) { throw "dotnet publish ist fehlgeschlagen ($LASTEXITCODE)" }

Write-Host "3/4 Lizenzen und Hinweise"
Copy-Item "$Root\LICENSE", "$Root\THIRD_PARTY_LICENSES.md" $Dist
@"
Nicht im Paket enthalten:

1. Apples USB-Treiber: bitte die App "Apple-Geräte" aus dem Microsoft Store oder iTunes installieren.
2. Die libimobiledevice-Werkzeuge (idevice_id.exe, ideviceinfo.exe, idevicepair.exe,
   idevicebackup2.exe, ideviceinstaller.exe samt DLLs): in den Ordner "tools" neben OpenDockUI.exe
   legen oder in den PATH aufnehmen.
"@ | Set-Content "$Dist\HINWEIS-VORAUSSETZUNGEN.txt" -Encoding UTF8

if ($ToolsZip) {
    Write-Host "    Gerätewerkzeuge und Quelltexte übernehmen"
    New-Item -ItemType Directory -Force "$Dist\licenses", "$Dist\sources" | Out-Null
    $zip = Join-Path $env:TEMP "opendock-tools.zip"
    Invoke-WebRequest $ToolsZip -OutFile $zip
    $tmp = Join-Path $env:TEMP "opendock-tools"
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
    Expand-Archive $zip $tmp
    Get-ChildItem $tmp -Recurse -Include *.exe, *.dll | Copy-Item -Destination "$Dist\tools"
    Get-ChildItem $tmp -Recurse -Include COPYING*, LICENSE*, *.txt | Copy-Item -Destination "$Dist\licenses"
    foreach ($p in "libplist", "libimobiledevice-glue", "libusbmuxd", "libimobiledevice", "ideviceinstaller") {
        try { Invoke-WebRequest "https://github.com/libimobiledevice/$p/archive/refs/heads/master.zip" -OutFile "$Dist\sources\$p-master.zip" }
        catch { Write-Warning "Quelltext für $p bitte manuell ergänzen" }
    }
    "Quelltexte der mitgelieferten Werkzeuge. Die exakt verwendeten Versionen stehen im Werkzeug-Archiv: $ToolsZip" |
        Set-Content "$Dist\sources\README.txt" -Encoding UTF8
}

Write-Host "4/4 ZIP"
Compress-Archive -Force "$Dist\*" "$Dist.zip"
Write-Host "Fertig: $Dist.zip  (OpenDockUI.exe oder opendock.exe starten)"
