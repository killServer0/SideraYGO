param([string]$QtPath, [switch]$Capture)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path "$PSScriptRoot/../..").Path
if (!$QtPath) { $QtPath = $env:SIDERA_QT_PATH }
if (!$QtPath -and (Test-Path "$repo/.codex/local.psd1")) {
    $QtPath = (Import-PowerShellDataFile "$repo/.codex/local.psd1").QtPath
}
if (!$QtPath) { $QtPath = "$repo/build/qt-sdk/6.8.3/msvc2022_64" }
$out = (New-Item -Force -ItemType Directory "$repo/build/effect-lab").FullName
$options = @("$out/presets.ini")
if ($Capture) {
    $env:QT_QPA_FONTDIR = "$env:WINDIR/Fonts"
    $env:QT_QPA_PLATFORM = 'offscreen'
    $env:QT_QUICK_BACKEND = 'software'
    $options = @("$out/check.ini", "$out/preview.png")
}
& "$QtPath/bin/qml.exe" "$PSScriptRoot/Lab.qml" -- @options
exit $LASTEXITCODE
