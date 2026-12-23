param(
    [ValidateSet('Setup', 'Build', 'Test', 'Package', 'Preview', 'Run')][string]$Action = 'Build',
    [string]$QtPath,
    [string]$DataRoot,
    [string]$Replay,
    [ValidateNotNullOrEmpty()][string]$Focus,
    [ValidateSet('Duel','Home','Phase','Startup','Dice')][string]$Scene = 'Duel',
    [uint32]$CardCode = 14558127
)
$ErrorActionPreference = 'Stop'
if ($Focus -and $Action -notin @('Build','Test','Package')) { throw '-Focus 只用于 Build、Test、Package' }
$explicitDataRoot = $PSBoundParameters.ContainsKey('DataRoot') -and $DataRoot
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$localFile = Join-Path $repoRoot '.codex/local.psd1'
$local = if (Test-Path -LiteralPath $localFile) { Import-PowerShellDataFile -LiteralPath $localFile } else { @{} }
if (-not $QtPath) { $QtPath = $env:SIDERA_QT_PATH }
if (-not $QtPath) { $QtPath = $local.QtPath }
if (-not $QtPath) { $QtPath = Join-Path $repoRoot 'build/qt-sdk/6.8.3/msvc2022_64' }
if (-not $DataRoot) { $DataRoot = Join-Path $repoRoot 'build/dev-data' }
if (-not $Replay) { $Replay = $local.Replay }

function Invoke-Native([string]$File, [string[]]$Arguments) {
    & $File @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$File 失败，退出码：$LASTEXITCODE" }
}

function Invoke-ExtraTests {
    # 日常运行包有完整快照时，用客户端定位规则检查新卡和脚本变化。CI 精简夹具不作全库统计。
    if ((Test-Path 'build/sideraygo-portable/resources/active.json') -and (Get-Command node -ErrorAction SilentlyContinue)) {
        $version = & node -p 'process.versions.node'
        if ([version]$version -ge [version]'22.13.0') {
            $report = 'build/effect-audit.json'
            $audit = @('tools/effect_audit.mjs', '--output', $report)
            if (Test-Path $report) { $audit += @('--compare', $report) }
            Invoke-Native 'node' $audit
        }
    }
    Invoke-Native 'python' @('-B', '-m', 'unittest', 'discover', '-s', 'tests', '-p', '*_test.py')
    Invoke-Native 'python' @('-B', 'tests/replay_hand_visibility_test.py')
    foreach ($test in @('card_data_compat_test', 'deck_share_test')) {
        $output = Join-Path $repoRoot "build/$test.exe"
        # 与录像回归一致，静态链接 MinGW 运行库，避免 Python/Qt 等 PATH 中的 DLL 冲突。
        $sources = @("tests/$test.cpp")
        if ($test -eq 'deck_share_test') { $sources += 'gframe/deck_share.cpp' }
        Invoke-Native 'g++' (@('-std=c++17', '-static', '-DYGOPRO_HEADLESS', '-Isqlite3') + $sources + @('-o', $output))
        Invoke-Native $output @()
    }
}

Push-Location $repoRoot
$savedEnvironment = @{}
foreach ($name in @('PATH', 'QT_PLUGIN_PATH', 'QT_QPA_PLATFORM', 'QT_QUICK_BACKEND', 'YGO_ENGINE_TEST_DATA', 'YGO_ENGINE_TEST_REPLAY')) {
    $savedEnvironment[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
}
try {
    if ($Action -eq 'Run') {
        $executable = Join-Path $repoRoot 'SideraYGO.exe'
        if (-not (Test-Path -LiteralPath $executable)) { throw '请先运行 Package 生成运行包。' }
        Remove-Item Env:QT_QPA_PLATFORM, Env:QT_QUICK_BACKEND -ErrorAction SilentlyContinue
        $launchOptions = @{
            FilePath = $executable
            WorkingDirectory = Split-Path $executable
            WindowStyle = 'Normal'
            PassThru = $true
            Wait = $true
        }
        # 日常入口与双击 EXE 一致；只有明确传入 DataRoot 才使用外部资源。
        if ($explicitDataRoot) { $launchOptions.ArgumentList = @('--data-root', ('"' + (Resolve-Path -LiteralPath $DataRoot).Path + '"')) }
        $process = Start-Process @launchOptions
        if ($process.ExitCode -ne 0) { throw "客户端退出码：$($process.ExitCode)" }
        return
    }
    if ($Action -eq 'Setup') {
        & (Join-Path $PSScriptRoot 'prepare-dependencies.ps1')
        # 只在新目录复制白名单资源；不复制账号、配置或玩家卡组，不覆盖既有测试数据。
        if (-not (Test-Path -LiteralPath $DataRoot) -and $local.DataSource) {
            foreach ($name in @('cards.cdb', 'script')) {
                if (-not (Test-Path -LiteralPath (Join-Path $local.DataSource $name))) { throw "测试资源源目录缺少 $name" }
            }
            New-Item -ItemType Directory -Path $DataRoot | Out-Null
            foreach ($name in @('cards.cdb', 'script', 'lflist.conf', 'strings.conf')) {
                $source = Join-Path $local.DataSource $name
                if (Test-Path -LiteralPath $source) { Copy-Item -LiteralPath $source -Destination $DataRoot -Recurse }
            }
            $deckDirectory = Join-Path $DataRoot 'deck'
            New-Item -ItemType Directory -Path $deckDirectory | Out-Null
            @('#created by Sidera development setup', '#main') + @('89631139') * 40 + @('#extra', '!side') |
                Set-Content -LiteralPath (Join-Path $deckDirectory 'Sidera-test.ydk') -Encoding utf8
        }
        if (-not (Test-Path -LiteralPath (Join-Path $QtPath 'bin/qmake.exe'))) {
            Write-Warning 'Qt 尚未配置。请按 README 设置 .codex/local.psd1 或 SIDERA_QT_PATH。'
        }
        Write-Output '依赖准备完成；构建前请确认 Qt 和 build/dev-data。'
        return
    }

    if (-not (Test-Path -LiteralPath (Join-Path $DataRoot 'cards.cdb')) -or
        -not (Test-Path -LiteralPath (Join-Path $DataRoot 'script'))) {
        throw '缺少测试资源。请设置 .codex/local.psd1 的 DataSource 后运行 Setup，或指定 -DataRoot。'
    }
    $DataRoot = (Resolve-Path -LiteralPath $DataRoot).Path
    if (-not (Get-ChildItem -LiteralPath (Join-Path $DataRoot 'deck') -Filter '*.ydk' -File -Recurse -ErrorAction SilentlyContinue)) {
        throw '测试资源需要非空 deck/*.ydk；请使用独立测试卡组，不要指向玩家真实数据。'
    }
    if ($Action -eq 'Preview') {
        # 独立工具只导出隐藏窗口，不启动正式客户端，也不切换运行包。
        $QtPath = (Resolve-Path -LiteralPath $QtPath).Path
        $build = Join-Path $repoRoot 'build/sidera-main'
        $env:PATH = (Join-Path $QtPath 'bin') + ';' + $env:PATH
        $plugins = & (Join-Path $PSScriptRoot 'prepare-webp.ps1') -QtPath $QtPath -BuildPath $build
        Invoke-Native 'cmake' @('-S', '.', '-B', $build, '-G', 'Visual Studio 17 2022', '-A', 'x64', "-DCMAKE_PREFIX_PATH=$QtPath", '-DBUILD_TESTING=ON')
        Invoke-Native 'cmake' @('--build', $build, '--config', 'Release', '--target', 'sidera_preview', '--parallel', '4')
        Invoke-Native (Join-Path $build 'Release/sidera_preview.exe') @($DataRoot, $Scene.ToLowerInvariant(), $CardCode, (Join-Path $plugins 'plugins'))
        return
    }
    if ($Replay) {
        $env:YGO_ENGINE_TEST_REPLAY = (Resolve-Path -LiteralPath $Replay).Path
    } else {
        Remove-Item Env:YGO_ENGINE_TEST_REPLAY -ErrorAction SilentlyContinue
        Write-Output '未指定 Replay；外部历史录像用例会明确跳过。'
    }

    $QtPath = (Resolve-Path -LiteralPath $QtPath).Path
    $env:PATH = (Join-Path $QtPath 'bin') + ';' + $env:PATH
    $env:QT_QPA_PLATFORM = 'offscreen'
    $env:QT_QUICK_BACKEND = 'software'
    $env:YGO_ENGINE_TEST_DATA = $DataRoot
    if ($Action -eq 'Test') {
        # 复用 Build 已准备的 WebP 插件，独立执行卡图测试时也能读写高清夹具。
        $plugins = Join-Path $repoRoot 'build/sidera-main/qt-imageformats/plugins'
        if (Test-Path -LiteralPath $plugins) { $env:QT_PLUGIN_PATH = "$plugins;$env:QT_PLUGIN_PATH" }
        if ($Focus) {
            . (Join-Path $PSScriptRoot 'focused-tests.ps1')
            $plan = Get-SideraTestPlan 'build/sidera-main' Release $Focus
            Invoke-SideraTestPlan $plan 'build/sidera-main' Release
        } else {
            Invoke-Native 'ctest' @('--test-dir', 'build/sidera-main', '-C', 'Release', '--parallel', '2', '--output-on-failure', '--no-tests=error')
        }
    } else {
        & (Join-Path $repoRoot 'client-qt/build.ps1') -QtPath $QtPath -DataRoot $DataRoot -Deploy:($Action -eq 'Package') -Focus $Focus
    }
    if (!$Focus) { Invoke-ExtraTests }
} finally {
    foreach ($name in $savedEnvironment.Keys) { [Environment]::SetEnvironmentVariable($name, $savedEnvironment[$name], 'Process') }
    Pop-Location
}
