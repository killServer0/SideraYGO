# 仅保存 Windows 依赖库的能力检查和类型大小。绝不从缓存执行脚本或导入其他 CMake 选项。
function Get-SideraProbeKey([string]$Root, [string]$QtPath) {
    $files = git -C $Root ls-files -- '*CMakeLists.txt' '*.cmake' 'client-qt/build.ps1' 'tools/windows/ci-package.ps1' 'tools/windows/cmake-probes.ps1' 'tools/windows/prepare-dependencies.ps1'
    if ($LASTEXITCODE -or !$files -or !$env:VCToolsVersion -or !$env:WindowsSDKVersion) { throw '缺少构建环境信息' }
    $inputs = @(
        $env:ImageOS, $env:ImageVersion, $env:VSCMD_ARG_TGT_ARCH, $env:VCToolsVersion, $env:WindowsSDKVersion,
        $env:CL, $env:_CL_, $env:CFLAGS, $env:CXXFLAGS, $env:LDFLAGS, $env:INCLUDE, $env:LIB,
        (Get-FileHash (Get-Command cl.exe).Source).Hash,
        (Get-FileHash (Get-Command cmake.exe).Source).Hash,
        (Get-FileHash "$QtPath/bin/Qt6Core.dll").Hash
    )
    foreach ($path in $files) { $inputs += "$path=$((Get-FileHash -LiteralPath "$Root/$path").Hash)" }
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes(($inputs -join "`n"))))
}

function Invoke-SideraConfigure([string[]]$Configure, [string]$Root, [string]$BuildPath, [string]$QtPath, [string]$Cache) {
    $pattern = '^(?:(?:HAVE_|EVENT__HAVE_|EVENT__SIZEOF_|ARCHIVE_CRYPTO_|SIZEOF_)[a-zA-Z0-9_]+|(?:DEV|GID|ID|U?INT(?:8|16|32|64|MAX|PTR)|MODE|OFF|PID|S?SIZE|UID)_T|(?:UNSIGNED_)?__INT64|MAJOR_IN_(?:MKDEV|SYSMACROS)|SAFE_TO_DEFINE_EXTENSIONS):INTERNAL=(?:TRUE|FALSE|[0-9]{0,4})$'
    $key = $null
    $options = @()
    try {
        $key = Get-SideraProbeKey $Root $QtPath
        if (Test-Path -LiteralPath $Cache -PathType Leaf) {
            $hash, $lines = Get-Content -LiteralPath $Cache
            $expected = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes("$key`n" + ($lines -join "`n"))))
            if ($hash -ceq $expected -and $lines.Count -gt 0 -and @($lines -cnotmatch $pattern).Count -eq 0) {
                $options = @($lines | ForEach-Object { "-D$_" })
            }
        }
    } catch { Write-Warning "无法复用配置探测，将重新检查。$_" }
    Write-Host "CMake reused probes: $($options.Count)"
    & cmake @Configure @options
    if ($LASTEXITCODE -and $options.Count) {
        Write-Warning '缓存配置失败，重新探测全部能力。'
        & cmake --fresh @Configure
    }
    if ($LASTEXITCODE) { throw 'Qt 客户端配置失败' }
    if (!$key) { return }
    try {
        $lines = @(Get-Content -LiteralPath "$BuildPath/CMakeCache.txt" | Where-Object { $_ -cmatch $pattern })
        $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes("$key`n" + ($lines -join "`n"))))
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Cache)) | Out-Null
        [IO.File]::WriteAllLines($Cache, (@($hash) + $lines))
        Write-Host "CMake saved probes: $($lines.Count)"
    } catch { Write-Warning "无法保存配置探测。$_" }
}
