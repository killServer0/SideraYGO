#requires -Version 7.2
# 在 prepare-release.ps1 的本地输出目录中生成单文件安装包，不接触私钥。
param(
    [Parameter(Mandatory)][string]$ReleaseDirectory,
    [string]$MakeNSIS = 'makensis.exe',
    [switch]$StageOnly
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ReleaseDirectory).Path
$target = "$root\SideraYGO-Setup.exe"
if (Test-Path -LiteralPath $target) { throw "安装包已存在：$target" }
$runtime = "$root\portable\build\sideraygo-portable"
$id = [IO.File]::ReadAllText("$runtime\current.txt").TrimEnd()
if ($id -cnotmatch '^[a-f0-9]{32}$') { throw '无效的发行版本目录' }
$program = "$runtime\versions\$id"
$release = Get-Content -Raw -LiteralPath "$program\release.json" | ConvertFrom-Json
if ($StageOnly) {
    # Actions 只生成候选文件，私钥留在发布机。签名后才能生成网站目录。
    if ($release.publicKey -cne [IO.File]::ReadAllText("$PSScriptRoot/release-public.xml").Trim() -or
        (Test-Path -LiteralPath "$root/assets/sidera-win-x64.json")) { throw '候选目录或发布公钥不符' }
    $bytes = [IO.File]::ReadAllBytes("$root/manifest.bin")
} else {
    $envelope = Get-Content -Raw -LiteralPath "$root\assets\sidera-win-x64.json" | ConvertFrom-Json
    $bytes = [Convert]::FromBase64String($envelope.manifest)
    $key = [Security.Cryptography.RSA]::Create()
    try {
        $key.FromXmlString($release.publicKey)
        if (!$key.VerifyData($bytes,[Convert]::FromBase64String($envelope.signature),
                [Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.RSASignaturePadding]::Pkcs1)) {
            throw '发行清单签名与客户端公钥不符'
        }
    } finally { $key.Dispose() }
}
$manifest = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
$build = [int]$release.build
if ($build -lt 1 -or $manifest.build -ne $build -or $manifest.format -cne 'SideraYGO-win-x64-1') {
    throw '发行清单与程序版本不一致'
}
$expected = @{}
foreach ($file in $manifest.components.files) { $expected.Add($file.path.Replace('/','\'), $file.sha256) }
foreach ($name in 'SideraYGO.exe','SideraEngine.exe','update-runtime.ps1') {
    if (!$expected.ContainsKey($name)) { throw "发行清单缺少 $name" }
}

# 仅为发行包内的已知文件生成卸载指令。逐层跳过目录链接，只移除空目录。
function Get-RemovalInstructions([string]$directory) {
    foreach ($item in Get-ChildItem -Force -LiteralPath $directory) {
        $path = [IO.Path]::GetRelativePath($program,$item.FullName)
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $path -match '[$"\r\n]') {
            throw "不支持的安装路径：$path"
        }
        if ($item.PSIsContainer) {
            '!insertmacro EnterDirectory "$VersionPath\{0}"' -f $path
            Get-RemovalInstructions $item.FullName
            'RMDir "$VersionPath\{0}"' -f $path
            '${EndIf}'
        } else {
            if ($path -notin 'release.json','deployment-smoke.log') {
                if ($expected[$path] -ne (Get-FileHash -LiteralPath $item.FullName).Hash) {
                    throw "发行文件校验失败：$path"
                }
                $expected.Remove($path)
            }
            'Delete "$VersionPath\{0}"' -f $path
        }
    }
}
$instructions = @(Get-RemovalInstructions $program)
if ($expected.Count) { throw '发行程序文件不完整' }
$list = [IO.Path]::GetTempFileName()
try {
    [IO.File]::WriteAllLines($list,[string[]]$instructions,[Text.UTF8Encoding]::new($true))
    $icon = (Resolve-Path -LiteralPath "$PSScriptRoot\..\..\client-qt\qml\art\sidera.ico").Path
    & $MakeNSIS /V2 /INPUTCHARSET UTF8 "/DINPUT=$root\portable" "/DOUTPUT=$target" "/DAPPICON=$icon" `
        "/DVERSION_ID=$id" "/DBUILD=$build" "/DREMOVE_LIST=$list" "$PSScriptRoot\installer.nsi"
    if ($LASTEXITCODE -ne 0) { throw "安装包编译失败：$LASTEXITCODE" }
    if (!$StageOnly) { & "$PSScriptRoot\stage-website-installer.ps1" -ReleaseDirectory $root }
    Get-FileHash -LiteralPath $target
} finally { Remove-Item -LiteralPath $list }
