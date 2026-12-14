param([string]$QtPath, [switch]$Capture, [switch]$BuildOnly)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path "$PSScriptRoot/../..").Path
if (!$QtPath) { $QtPath = $env:SIDERA_QT_PATH }
if (!$QtPath -and (Test-Path "$repo/.codex/local.psd1")) {
    $QtPath = (Import-PowerShellDataFile "$repo/.codex/local.psd1").QtPath
}
if (!$QtPath) { $QtPath = "$repo/build/qt-sdk/6.8.3/msvc2022_64" }
$QtPath = (Resolve-Path $QtPath).Path
$out = (New-Item -ItemType Directory -Force "$repo/build/size-lab").FullName
$build = "$out/native"
$binary = "$out/SideraSizeLab.exe"
& cmake -S $PSScriptRoot -B $build -G 'Visual Studio 17 2022' -A x64 "-DCMAKE_PREFIX_PATH=$QtPath"
if ($LASTEXITCODE) { throw "尺寸预览配置失败" }
& cmake --build $build --config Release --parallel 4
if ($LASTEXITCODE) { throw "尺寸预览编译失败" }
Copy-Item -LiteralPath "$build/Release/SideraSizeLab.exe" -Destination $binary
& "$QtPath/bin/windeployqt.exe" --release --no-translations --verbose 0 --qmldir "$repo/client-qt/qml" --dir $out $binary
if ($LASTEXITCODE) { throw "尺寸预览部署失败" }
Copy-Item -LiteralPath "$QtPath/plugins/platforms/qoffscreen.dll" -Destination "$out/platforms"
if ($Capture) {
    $env:QT_QPA_FONTDIR = "$env:WINDIR/Fonts"
    $env:QT_QPA_PLATFORM = 'offscreen'
    $env:QT_QUICK_BACKEND = 'software'
    $env:QT_FORCE_STDERR_LOGGING = '1'
    & $binary --check 2>&1 | Tee-Object -FilePath "$out/check.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/check.log" -SimpleMatch 'SIZE-LAB PASS' -Quiet)) {
        throw "尺寸预览未通过，请查看 $out/check.log"
    }
} elseif (!$BuildOnly) {
    & $binary
}
Write-Output $binary
