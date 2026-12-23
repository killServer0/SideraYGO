#requires -Version 5.1
# Windows 内置 PowerShell 后台运行。只处理程序版本目录，绝不访问游戏资源目录。
param([switch]$CheckOnly, [int]$ExpectedBuild)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression

# 直接写进程输出，不能混到 PowerShell 管道返回的压缩包或变更文件列表中。
function Send-ReleaseProgress([int]$Step,[long]$Received=0,[long]$Total=0) {
    [Console]::Out.WriteLine("SIDERA_PROGRESS=$Step,$Received,$Total")
    [Console]::Out.Flush()
}

function Read-ReleaseAsset([string]$Relative,[long]$Limit,$Transfer) {
    # 只认固定源。首装包由群文件还是 GitHub 分发，不影响检查地址。
    $manifest = $Relative -ceq 'sidera-win-x64.json'
    if (-not $manifest -and $Relative -cnotmatch '\Awin-[1-9][0-9]*/(client|engine|runtime|updater)\.zip\z') {
        throw '不支持的程序更新文件'
    }
    $uri = [uri]("https://ygo.xyk.one/sidera/updates/" + $Relative)
    $elapsed = [Diagnostics.Stopwatch]::StartNew()
    $timeout = if ($manifest) { 15000 } else { 300000 }
    $request = [Net.HttpWebRequest]::Create($uri)
    $request.AllowAutoRedirect = $false
    $request.UserAgent = 'SideraYGO-Windows'
    $request.Timeout = 10000
    $request.ReadWriteTimeout = 15000
    $response = $request.GetResponse()
    try {
        if ($manifest -and [int]$response.StatusCode -eq 204) { return }
        if ([int]$response.StatusCode -ne 200 -or $response.ContentLength -gt $Limit) { throw '更新响应异常' }
        $stream = $response.GetResponseStream()
        $data = [IO.MemoryStream]::new()
        try {
            $buffer = [byte[]]::new(65536)
            $lastReport = 0L
            while (($count = $stream.Read($buffer,0,$buffer.Length)) -gt 0) {
                if ($data.Length + $count -gt $Limit -or $elapsed.ElapsedMilliseconds -gt $timeout) { throw '下载超时或超过大小限制' }
                $data.Write($buffer,0,$count)
                if ($Transfer -and $elapsed.ElapsedMilliseconds - $lastReport -ge 80) {
                    Send-ReleaseProgress 0 ($Transfer.done + $data.Length) $Transfer.total
                    $lastReport = $elapsed.ElapsedMilliseconds
                }
            }
            return ,$data.ToArray()
        } finally { $data.Dispose(); $stream.Dispose() }
    } finally { $response.Dispose() }
}

function Test-ReleaseStartup([string]$Program) {
    $probe = [Diagnostics.ProcessStartInfo]::new()
    $probe.FileName = "$Program\SideraYGO.exe"
    $probe.WorkingDirectory = $Program
    $probe.UseShellExecute = $false
    $probe.CreateNoWindow = $true
    $probe.WindowStyle = 'Hidden'
    $probe.RedirectStandardError = $true
    $probe.Arguments = '--home-smoke-test --data-root "' + $Program + '"'
    $probe.EnvironmentVariables['QT_QPA_PLATFORM'] = 'offscreen'
    $probe.EnvironmentVariables['QT_QUICK_BACKEND'] = 'software'
    $probe.EnvironmentVariables['QT_QPA_FONTDIR'] = "$env:SystemRoot\Fonts"
    $probe.EnvironmentVariables['PATH'] = "$env:SystemRoot\System32;$env:SystemRoot"
    foreach ($name in @('QT_PLUGIN_PATH','QT_QPA_PLATFORM_PLUGIN_PATH','QML_IMPORT_PATH','QML2_IMPORT_PATH')) {
        $probe.EnvironmentVariables.Remove($name)
    }
    # 主窗口能启动并不能证明引擎、Lua 和 SQLite 驱动可用。
    $engine = [Diagnostics.ProcessStartInfo]::new()
    $engine.FileName = "$Program\SideraEngine.exe"
    $engine.WorkingDirectory = $Program
    $engine.Arguments = '--check-engine'
    $engine.UseShellExecute = $false
    $engine.CreateNoWindow = $true
    $engine.WindowStyle = 'Hidden'
    $engine.EnvironmentVariables['PATH'] = $probe.EnvironmentVariables['PATH']
    $engine.EnvironmentVariables.Remove('QT_PLUGIN_PATH')
    $process = [Diagnostics.Process]::Start($engine)
    try {
        if (-not $process.WaitForExit(15000)) { $process.Kill(); throw '新引擎启动超时' }
        if ($process.ExitCode -ne 0) { throw '新引擎启动验证失败' }
    } finally { $process.Dispose() }
    $process = [Diagnostics.Process]::Start($probe)
    try {
        $log = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit(30000)) { $process.Kill(); throw '新版本启动超时' }
        if ($process.ExitCode -ne 0 -or $log.Result -notmatch 'Home first frame: PASS') { throw '新版本启动验证失败' }
        [IO.File]::WriteAllText("$Program\deployment-smoke.log",$log.Result)
    } finally { $process.Dispose() }
}

function Assert-ReleasePath([string]$Path) {
    $entry = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($entry -and ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw '程序路径经过链接' }
}

function Get-ReleaseHash([string]$Path) {
    # 从其他版本的 PowerShell 启动客户端时，继承的模块路径可能不包含 Get-FileHash。
    $stream = [IO.File]::OpenRead($Path)
    try {
        $hash = [Security.Cryptography.SHA256]::Create()
        try { return [BitConverter]::ToString($hash.ComputeHash($stream)).Replace('-','') }
        finally { $hash.Dispose() }
    } finally { $stream.Dispose() }
}

function Get-ReleaseTransfer($Components,[string]$Program) {
    $transfer = @{ total=0L; done=0L; reuse=@{} }
    foreach ($component in $Components) {
        $needed = $false
        foreach ($file in $component.files) {
            $source = $Program
            foreach ($segment in $file.path.Split('/')) {
                $source += "\" + $segment
                Assert-ReleasePath $source
            }
            if ([IO.File]::Exists($source) -and (Get-ReleaseHash $source) -eq $file.sha256) {
                $transfer.reuse[$file.path] = $true
            } else { $needed = $true }
        }
        if ($needed) { $transfer.total += [long]$component.size }
    }
    return $transfer
}

function Copy-ReleaseComponent($Component,[string]$Program,[string]$Stage,[int]$Build,$Transfer) {
    $archive = $null
    $memory = $null
    try {
        foreach ($file in $Component.files) {
            $source = "$Program\$($file.path)"
            $target = "$Stage\$($file.path)"
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target)) | Out-Null
            $part = $Program
            foreach ($segment in $file.path.Split('/')) {
                $part += "\$segment"
                Assert-ReleasePath $part
            }
            if ($Transfer.reuse[$file.path]) {
                [IO.File]::Copy($source,$target)
            } else {
                # 只报告实际替换的文件，供安装完成后判断当前窗口能否切换引擎。
                $file
                if (-not $archive) {
                    $bytes = Read-ReleaseAsset "win-$Build/$($Component.name).zip" $Component.size $Transfer
                    $Transfer.done += $bytes.Length
                    Send-ReleaseProgress 0 $Transfer.done $Transfer.total
                    $hash = [Security.Cryptography.SHA256]::Create()
                    try { $sum = [BitConverter]::ToString($hash.ComputeHash($bytes)).Replace('-','') }
                    finally { $hash.Dispose() }
                    if ($bytes.Length -ne $Component.size -or $sum -ne $Component.sha256) { throw '程序包校验失败' }
                    $memory = [IO.MemoryStream]::new($bytes,$false)
                    $archive = [IO.Compression.ZipArchive]::new($memory,[IO.Compression.ZipArchiveMode]::Read)
                }
                # 只按签名清单指定的目标写文件，不使用压缩包提供的路径解压。
                $entry = $archive.GetEntry($file.path)
                if (-not $entry -or $entry.Length -ne $file.size) { throw '程序包文件不完整' }
                $inputStream = $entry.Open()
                try {
                    $outputStream = [IO.File]::Open($target,[IO.FileMode]::CreateNew)
                    try { $inputStream.CopyTo($outputStream) } finally { $outputStream.Dispose() }
                } finally { $inputStream.Dispose() }
            }
        }
    } finally {
        if ($archive) { $archive.Dispose() }
        if ($memory) { $memory.Dispose() }
    }
}

function Install-ClientRelease([string]$Program, [switch]$CheckOnly, [int]$ExpectedBuild) {
    $version = [IO.Path]::GetFileName($Program)
    $versions = [IO.Path]::GetDirectoryName($Program)
    $install = [IO.Path]::GetDirectoryName($versions)
    if ($version -cnotmatch '^[0-9a-f]{32}$' -or [IO.Path]::GetFileName($versions) -ne 'versions') { throw '程序版本目录无效' }
    for ($path=$Program; $path; $path=[IO.Path]::GetDirectoryName($path)) { Assert-ReleasePath $path }
    foreach ($path in @("$Program\release.json","$install\current.txt","$install\.release.lock")) { Assert-ReleasePath $path }
    $lock = [IO.File]::Open("$install\.release.lock",'OpenOrCreate','ReadWrite','None')
    try {
        if ([IO.File]::ReadAllText("$install\current.txt").Trim() -cne $version) { return }
        $state = [IO.File]::ReadAllText("$Program\release.json") | ConvertFrom-Json
        if ([int]$state.build -lt 1) { throw '本地发行版本无效' }
        $response = Read-ReleaseAsset 'sidera-win-x64.json' 2MB
        if ($null -eq $response) { return }
        $envelope = [Text.Encoding]::UTF8.GetString($response) | ConvertFrom-Json
        $bytes = [Convert]::FromBase64String($envelope.manifest)
        $signature = [Convert]::FromBase64String($envelope.signature)
        $key = [Security.Cryptography.RSA]::Create()
        try {
            $key.FromXmlString($state.publicKey)
            if ($key.KeySize -lt 2048 -or -not $key.VerifyData($bytes,$signature,[Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.RSASignaturePadding]::Pkcs1)) {
                throw '客户端更新签名无效'
            }
        } finally { $key.Dispose() }
        $release = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
        if ($release.format -cne 'SideraYGO-win-x64-1' -or $release.build -notmatch '^[1-9][0-9]*$') { throw '发行清单格式无效' }
        $build = [int]$release.build
        if ($build -le [int]$state.build) { return }

        $paths = @{}
        $total = 0L
        foreach ($component in $release.components) {
            if ($component.name -cnotin @('client','engine','runtime','updater') -or
                $component.size -lt 1 -or $component.size -gt 256MB -or $component.sha256 -notmatch '^[a-f0-9]{64}$') { throw '组件无效' }
            foreach ($file in $component.files) {
                $name = $file.path
                $total += [long]$file.size
                if ($name -notmatch '^[a-z0-9_ +@.-]+(/[a-z0-9_ +@.-]+)*$' -or $name -match '(^|/)(con|prn|aux|nul|com\d|lpt\d)([./]|$)|[. ](/|$)' -or
                    $name -match '^(resources|deck|user|replay|release\.json|deployment-smoke\.log)(/|$)' -or $paths.ContainsKey($name) -or
                    $file.sha256 -notmatch '^[a-f0-9]{64}$' -or $file.size -lt 0 -or $total -gt 512MB -or $paths.Count -ge 10000) {
                    throw '程序清单包含无效路径、重复文件或异常大小'
                }
                $paths[$name] = $true
            }
        }
        foreach ($required in @('SideraYGO.exe','SideraEngine.exe','update-runtime.ps1','publish-runtime.ps1','cleanup-runtime.ps1','LICENSE','THIRD_PARTY_NOTICES.md')) {
            if (-not $paths.ContainsKey($required)) { throw '程序清单缺少必需文件' }
        }
        # 检查只读取签名清单。确认后重新验签，目标变化时再次询问。
        if ($CheckOnly -or ($ExpectedBuild -and $ExpectedBuild -ne $build)) {
            if ($release.notes -is [string] -and $release.notes.Trim() -and [Text.Encoding]::UTF8.GetByteCount($release.notes) -le 16384) {
                Write-Output ('SIDERA_NOTES=' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($release.notes)))
            }
            Write-Output "SIDERA_AVAILABLE=$build"
            return
        }
        $next = [guid]::NewGuid().ToString('N')
        $stage = "$install\.package-$next"
        if (Test-Path -LiteralPath $stage) { throw '暂存目录已被占用' }
        [IO.Directory]::CreateDirectory($stage) | Out-Null
        try {
            $transfer = Get-ReleaseTransfer $release.components $Program
            Send-ReleaseProgress 0 0 $transfer.total
            $changed = @(foreach ($component in $release.components) {
                Copy-ReleaseComponent $component $Program $stage $build $transfer
            })
            Send-ReleaseProgress 1
            foreach ($component in $release.components) {
                foreach ($file in $component.files) {
                    $target = "$stage\$($file.path)"
                    if (([IO.FileInfo]$target).Length -ne $file.size -or (Get-ReleaseHash $target) -ne $file.sha256) {
                        throw '程序文件校验失败'
                    }
                }
            }
            $state.PSObject.Properties.Remove('engineUpdate')
            # 日志是只读文本，不影响引擎独立切换。
            $changed = @($changed | Where-Object { $_.path -cne 'release-notes.txt' })
            if ($changed.Count -eq 1 -and $changed[0].path -ceq 'SideraEngine.exe') {
                $state | Add-Member -NotePropertyName engineUpdate -NotePropertyValue @{
                    from=$version; sha256=$changed[0].sha256
                }
            }
            $state.build = $build
            [IO.File]::WriteAllText("$stage\release.json",($state | ConvertTo-Json -Compress))
            Send-ReleaseProgress 2
            Test-ReleaseStartup $stage
            Send-ReleaseProgress 3
            & "$Program\publish-runtime.ps1" -InstallPath $install -StagingPath $stage -Version $next -ExpectedCurrent $version
            Write-Output "SIDERA_READY=$build"
        } finally {
            if ((Test-Path -LiteralPath $stage) -and [IO.Path]::GetDirectoryName($stage) -eq $install -and
                [IO.Path]::GetFileName($stage) -ceq ".package-$next") {
                Assert-ReleasePath $stage
                # 失败只回收本次清单文件和空目录，未知文件保留。
                $directories = @{}
                foreach ($name in @($paths.Keys) + @('release.json','deployment-smoke.log')) {
                    $path = $stage
                    foreach ($segment in $name.Split('/')) {
                        $path += "\$segment"
                        Assert-ReleasePath $path
                        if ([IO.Directory]::Exists($path)) { $directories[$path] = $true }
                    }
                    if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
                }
                foreach ($dir in $directories.Keys | Sort-Object Length -Descending) { [IO.Directory]::Delete($dir,$false) }
                [IO.Directory]::Delete($stage,$false)
            }
        }
    } finally { $lock.Dispose() }
}

if ($MyInvocation.InvocationName -ne '.') {
    try { Install-ClientRelease $PSScriptRoot -CheckOnly:($CheckOnly -or !$ExpectedBuild) -ExpectedBuild $ExpectedBuild }
    catch { Write-Warning '本次程序更新未完成，下次启动重试。'; exit 1 }
}
