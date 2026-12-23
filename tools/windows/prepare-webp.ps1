# 共享 SDK 未安装 Qt Image Formats 时，单独准备同版本 WebP 插件。
param([Parameter(Mandatory)][string]$QtPath, [Parameter(Mandatory)][string]$BuildPath)
$ErrorActionPreference = 'Stop'
if (Test-Path -LiteralPath (Join-Path $QtPath 'plugins/imageformats/qwebp.dll')) { return $QtPath }
$version = & (Join-Path $QtPath 'bin/qmake.exe') -query QT_VERSION
if ($version -ne '6.8.3') { throw '请在当前 SDK 中安装匹配版本的 Qt Image Formats' }
$root = Join-Path $BuildPath 'qt-imageformats'
New-Item -ItemType Directory -Force -Path $root | Out-Null
$archive = Join-Path $root 'qtimageformats.7z'
$url = 'https://download.qt.io/online/qtsdkrepository/windows_x86/desktop/qt6_683/qt6_683/qt.qt6.683.addons.qtimageformats.win64_msvc2022_64/6.8.3-0-202503201308qtimageformats-Windows-Windows_11_23H2-MSVC2022-Windows-Windows_11_23H2-X86_64.7z'
if (!(Test-Path -LiteralPath $archive)) {
    & curl.exe --fail --silent --show-error --location --retry 3 --output "$archive.part" $url
    if ($LASTEXITCODE) { throw 'Qt Image Formats 下载失败' }
    Move-Item -LiteralPath "$archive.part" -Destination $archive
}
if ((Get-FileHash -LiteralPath $archive).Hash -ne '55F4D6AEB3270DA0D3F88318E704AADF73DBD4C64B6DD17811CC5988062A5CD0') {
    throw 'Qt Image Formats 摘要不匹配'
}
if ($env:GITHUB_ACTIONS -eq 'true') {
    # Windows Server 2022 自带的 tar 缺少 LZMA 解码器。只取已校验归档中的插件和 SBOM。
    & 7z.exe x -y "-o$root" $archive 'plugins/imageformats/qwebp.dll' 'plugins/imageformats/qwebpd.dll' 'sbom/*' | Out-Host
} else {
    & tar -xf $archive -C $root plugins/imageformats/qwebp.dll plugins/imageformats/qwebpd.dll sbom
}
if ($LASTEXITCODE) { throw 'Qt Image Formats 解压失败' }
return $root
