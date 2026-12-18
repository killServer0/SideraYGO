param([string]$QtPath, [switch]$Check, [switch]$Snapshot)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path "$PSScriptRoot/../..").Path
if (!$QtPath) { $QtPath = $env:SIDERA_QT_PATH }
if (!$QtPath -and (Test-Path "$repo/.codex/local.psd1")) {
    $QtPath = (Import-PowerShellDataFile "$repo/.codex/local.psd1").QtPath
}
if (!$QtPath) { $QtPath = "$repo/build/qt-sdk/6.8.3/msvc2022_64" }
$QtPath = (Resolve-Path $QtPath).Path
$out = (New-Item -ItemType Directory -Force "$repo/build/side-lab").FullName
$build = "$out/native"
$binary = "$out/SideraSideLab.exe"
& cmake -S $repo -B $build -G 'Visual Studio 17 2022' -A x64 "-DCMAKE_PREFIX_PATH=$QtPath" -DBUILD_TESTING=ON
if ($LASTEXITCODE) { throw '换备工具配置失败' }
& cmake --build $build --config Release --target SideraSideLab --parallel 4
if ($LASTEXITCODE) { throw '换备工具编译失败' }
Copy-Item -LiteralPath "$build/Release/SideraSideLab.exe","$build/Release/SideraEngine.exe" -Destination $out
& "$QtPath/bin/windeployqt.exe" --release --no-translations --verbose 0 --qmldir "$repo/client-qt/qml" --dir $out $binary
if ($LASTEXITCODE) { throw '换备工具部署失败' }
Copy-Item -LiteralPath "$QtPath/plugins/platforms/qoffscreen.dll" -Destination "$out/platforms"
$webp = & "$repo/tools/windows/prepare-webp.ps1" -QtPath $QtPath -BuildPath $build
Copy-Item -LiteralPath "$webp/plugins/imageformats/qwebp.dll" -Destination "$out/imageformats"
if ($Check) {
    $env:QT_QPA_FONTDIR = "$env:WINDIR/Fonts"
    $env:QT_QPA_PLATFORM = 'offscreen'
    $env:QT_QUICK_BACKEND = 'software'
    $env:QT_FORCE_STDERR_LOGGING = '1'
    $options = @('--check')
    if ($Snapshot) { $options += '--snapshot' }
    & $binary @options 2>&1 | Tee-Object -FilePath "$out/check.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/check.log" -SimpleMatch 'SIDE-LAB PASS' -Quiet)) {
        throw '换备工具检查失败，请查看 build/side-lab/check.log'
    }
}
Write-Output $binary
