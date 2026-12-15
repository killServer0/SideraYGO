# 在临时副本中使用一次性签名和本地资产。发布器使用 pwsh，后台助手使用系统 Windows PowerShell。
param([string]$Fixture)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot
if (-not $Fixture) {
    $install = Join-Path $repo 'build/sideraygo-portable'
    $version = [IO.File]::ReadAllText("$install\current.txt").Trim()
    if ($version -cnotmatch '^[a-f0-9]{32}$') { throw '请先生成运行包' }
    $build = Join-Path $repo 'build'
    $fixture = Join-Path $build ('release-test-' + [guid]::NewGuid().ToString('N'))
    $signer = [Security.Cryptography.RSA]::Create(2048)
    try {
        & "$repo\tools\windows\prepare-release.ps1" -PackageDirectory "$install\versions\$version" -OutputDirectory $fixture -BuildNumber 2 -SigningKey $signer
        & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -File $PSCommandPath -Fixture $fixture
        if ($LASTEXITCODE) { throw '发行包本地更新验证失败' }
    } finally {
        $signer.Dispose()
        if ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($fixture)) -eq $build -and [IO.Path]::GetFileName($fixture) -cmatch '^release-test-[0-9a-f]{32}$' -and [IO.Directory]::Exists($fixture)) {
            Remove-Item -LiteralPath $fixture -Recurse -Force
        }
    }
    return
}
if ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($fixture)) -ne "$repo\build" -or
    [IO.Path]::GetFileName($fixture) -cnotmatch '^release-test-[0-9a-f]{32}$') { throw '需要隔离测试目录' }
$install = "$fixture\portable\build\sideraygo-portable"
function Get-TestVersion { [IO.File]::ReadAllText("$install\current.txt").Trim() }
$old = Get-TestVersion
$program = "$install\versions\$old"
. "$program\update-runtime.ps1"
$requests = [Collections.Generic.List[string]]::new()
function Read-ReleaseAsset([string]$Relative,[long]$Limit) {
    $requests.Add($Relative)
    $bytes = [IO.File]::ReadAllBytes("$fixture\assets\" + [IO.Path]::GetFileName($Relative))
    if ($bytes.Length -gt $Limit) { throw '超出读取限制' }
    if ($fault -eq 'signature' -and $Relative -like '*.json') {
        $wrapper = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
        $sig = [Convert]::FromBase64String($wrapper.signature)
        $sig[0] = $sig[0] -bxor 1
        $wrapper.signature = [Convert]::ToBase64String($sig)
        $bytes = [Text.Encoding]::UTF8.GetBytes(($wrapper | ConvertTo-Json -Compress))
    }
    if ($fault -eq 'archive' -and $Relative -like '*.zip') { $bytes[0] = $bytes[0] -bxor 1 }
    return ,$bytes
}
$state = [IO.File]::ReadAllText("$program\release.json") | ConvertFrom-Json
$state.build = 1
[IO.File]::WriteAllText("$program\release.json",($state | ConvertTo-Json -Compress))
$expected = (Get-FileHash -LiteralPath "$program\SideraYGO.exe").Hash
[IO.File]::WriteAllText("$program\SideraYGO.exe",'old fixture')
$realProbe = ${function:Test-ReleaseStartup}
function Test-ReleaseStartup([string]$Directory) {
    if ($fault -eq 'startup') { throw 'simulated startup failure' }
    & $realProbe $Directory
}
foreach ($fault in @('signature','archive','startup')) {
    $requests.Clear()
    $rejected = $false
    try { Install-ClientRelease $program } catch {
        if ($fault -eq 'startup' -and $_.Exception.Message -ne 'simulated startup failure') { throw }
        $rejected = $true
    }
    if (-not $rejected -or (Get-TestVersion) -ne $old -or (Get-ChildItem -LiteralPath $install -Filter '.package-*')) { throw "未安全拒绝 $fault" }
    if ($fault -eq 'signature' -and $requests.Count -ne 1) { throw '验签失败后继续下载' }
    if ($fault -eq 'archive' -and $requests -notcontains 'download/win-2/client.zip') { throw '未验证损坏的程序包' }
    Write-Output "PASS: rejected $fault"
}
$fault = ''
$requests.Clear()
Install-ClientRelease $program
$new = Get-TestVersion
if ($new -eq $old -or [IO.File]::ReadAllText("$install\.previous-$new").Trim() -ne $old -or
    [IO.File]::ReadAllText("$program\SideraYGO.exe") -ne 'old fixture' -or
    (Get-FileHash -LiteralPath "$install\versions\$new\SideraYGO.exe").Hash -ne $expected -or
    [IO.File]::ReadAllText("$install\versions\$new\deployment-smoke.log") -notmatch 'Home first frame: PASS' -or
    ($requests -join ',') -ne 'latest/download/sidera-win-x64.json,download/win-2/client.zip') { throw '未正确复用本地程序组件或切换版本' }
Write-Output 'PASS: only client.zip downloaded, isolated home smoke passed, old version retained'
$requests.Clear()
Install-ClientRelease "$install\versions\$new"
Install-ClientRelease $program
if ($requests.Count -ne 1 -or (Get-TestVersion) -ne $new) { throw '已是最新或已退出使用的包重复下载' }
Write-Output 'PASS: current version skips downloads and old version cannot overwrite it'
