#requires -Version 7.2
# 将当前发行包和校验信息放入同构建的上传目录，不切换线上清单。
param([Parameter(Mandatory)][string]$ReleaseDirectory)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ReleaseDirectory).Path
$setup = Get-Item -LiteralPath "$root\SideraYGO-Setup.exe"
$runtime = "$root\portable\build\sideraygo-portable"
$id = [IO.File]::ReadAllText("$runtime\current.txt").TrimEnd()
if ($id -cnotmatch '^[a-f0-9]{32}$') { throw '无效的发行版本目录' }
$release = Get-Content -LiteralPath "$runtime\versions\$id\release.json" -Raw | ConvertFrom-Json
$feed = "$root\assets\sidera-win-x64.json"
$envelope = Get-Content -LiteralPath $feed -Raw | ConvertFrom-Json
$bytes = [Convert]::FromBase64String($envelope.manifest)
$key = [Security.Cryptography.RSA]::Create()
try {
    $key.FromXmlString($release.publicKey)
    if (!$key.VerifyData($bytes,[Convert]::FromBase64String($envelope.signature),
            [Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.RSASignaturePadding]::Pkcs1)) {
        throw '更新清单签名与发行包不符'
    }
} finally { $key.Dispose() }
$manifest = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
$build = [int]$manifest.build
if ($build -lt 1 -or $manifest.format -cne 'SideraYGO-win-x64-1' -or $release.build -ne $build -or
    $setup.VersionInfo.ProductName -cne 'Sidera YGO' -or $setup.VersionInfo.FileVersion -cne "$build") {
    throw '安装包与更新清单版本不符'
}
$directory = "$root\assets\win-$build"
foreach ($name in 'client','engine','runtime','updater') {
    $component = @($manifest.components | Where-Object name -CEQ $name)
    if ($component.Count -ne 1 -or (Get-FileHash -LiteralPath "$directory\$name.zip").Hash -ne $component[0].sha256) {
        throw "更新组件校验失败：$name"
    }
}
$hash = (Get-FileHash -LiteralPath $setup.FullName).Hash
$feedHash = (Get-FileHash -LiteralPath $feed).Hash
if (Test-Path -LiteralPath "$root\build-info.json") {
    $info = Get-Content -LiteralPath "$root\build-info.json" -Raw | ConvertFrom-Json
    if ($info.sha256 -ne $hash -or $info.build -ne $build -or $info.manifestSha256 -ne $feedHash) {
        throw '安装包或清单与已有发行记录不符'
    }
}
$directory = Join-Path $directory installer
[IO.Directory]::CreateDirectory($directory) | Out-Null
$target = Join-Path $directory $setup.Name
if (!(Test-Path -LiteralPath $target)) { [IO.File]::Copy($setup.FullName,$target) }
if ((Get-FileHash -LiteralPath $target).Hash -ne $hash) { throw '上传目录中已有不同的安装包' }
$metadata = [ordered]@{ build=$build; size=$setup.Length; sha256=$hash; manifestSha256=$feedHash } | ConvertTo-Json -Compress
$path = "$directory\installer.json"
if (!(Test-Path -LiteralPath $path)) { [IO.File]::WriteAllText($path,$metadata) }
if ([IO.File]::ReadAllText($path) -cne $metadata) { throw '上传目录中已有不同的安装包记录' }
Write-Output "网站首装包已校验：$target"
