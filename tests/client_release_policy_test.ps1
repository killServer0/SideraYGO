# 只编译真实的更新控制器。用本地桩代替下载、安装和重启，不访问发行渠道。
param([string]$QtPath = $env:SIDERA_QT_PATH)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot
if (!$QtPath -and (Test-Path -LiteralPath "$repo\.codex\local.psd1")) {
    $QtPath = (Import-PowerShellDataFile -LiteralPath "$repo\.codex\local.psd1").QtPath
}
if (!$QtPath) { $QtPath = "$repo\build\qt-sdk\6.8.3\msvc2022_64" }
$QtPath = (Resolve-Path -LiteralPath $QtPath).Path
$temp = [IO.Path]::GetTempPath()
$root = Join-Path $temp ('sidera-policy-' + [guid]::NewGuid().ToString('N'))
$program = "$root\build\sideraygo-portable\versions\test"
[void][IO.Directory]::CreateDirectory($program)
try {
    @'
cmake_minimum_required(VERSION 3.21)
project(UpdatePolicy LANGUAGES CXX)
find_package(Qt6 REQUIRED COMPONENTS Core)
set(CMAKE_AUTOMOC ON)
add_executable(probe probe.cpp "${SRC}/client_release.cpp" "${SRC}/client_release.h")
target_include_directories(probe PRIVATE "${SRC}")
target_compile_options(probe PRIVATE /utf-8)
target_link_libraries(probe PRIVATE Qt6::Core)
'@ | Set-Content -LiteralPath "$root\CMakeLists.txt"
    @'
#include "client_release.h"
#include <QCoreApplication>
#include <QVariant>

int main(int argc, char** argv) {
    QCoreApplication app(argc, argv);
    sidera::ClientRelease client;
    QTimer::singleShot(30000, &app, [] { QCoreApplication::exit(10); });
    QObject::connect(&client, &sidera::ClientRelease::changed, &app, [&] {
        if (client.phase() == "checking" || client.phase() == "installing") return;
        if (client.phase() == "available" && client.build() == 2) client.install();
        else if (client.phase() == "ready" && client.property("fullInstaller").toBool())
            app.exit(client.launchUpdated() ? 0 : 11);
        else app.exit(client.checkResult() == "error" ? 12 : 13);
    }, Qt::QueuedConnection);
    client.check();
    return app.exec();
}
'@ | Set-Content -LiteralPath "$root\probe.cpp"
    # 指定 PATH 让 CMake 归一化 Windows 反斜杠，避免把托管工作区的 \a 当作转义。
    cmake -S $root -B "$root\obj" -G 'Visual Studio 17 2022' -A x64 "-DCMAKE_PREFIX_PATH:PATH=$QtPath" "-DSRC:PATH=$repo/client-qt/src"
    if ($LASTEXITCODE) { throw '更新测试配置失败' }
    cmake --build "$root\obj" --config Release --parallel 3
    if ($LASTEXITCODE) { throw '更新测试编译失败' }
    Copy-Item -LiteralPath "$root\obj\Release\probe.exe" -Destination $program
    '{}' | Set-Content -LiteralPath "$program\release.json"
    @'
param([switch]$CheckOnly, [int]$ExpectedBuild, [string]$PauseFile, [int]$WaitForClient)
if ((Get-ExecutionPolicy -Scope Process) -ne 'RemoteSigned') { exit 2 }
if ($CheckOnly -and !$ExpectedBuild) { 'SIDERA_AVAILABLE=2'; exit 0 }
if ($ExpectedBuild -ne 2) { exit 3 }
if ($PauseFile -and !$WaitForClient) { 'SIDERA_FULL'; 'SIDERA_SETUP=2'; exit 0 }
if (!$WaitForClient -or $PauseFile) { exit 4 }
[IO.File]::WriteAllText("$PSScriptRoot\restart.tmp", "$WaitForClient,$PID")
[IO.File]::Move("$PSScriptRoot\restart.tmp", "$PSScriptRoot\restart.txt")
'@ | Set-Content -LiteralPath "$program\update-runtime.ps1"

    $start = [Diagnostics.ProcessStartInfo]::new("$program\probe.exe")
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.Environment['PATH'] = "$QtPath\bin;$env:PATH"
    $start.Environment['PSExecutionPolicyPreference'] = 'Restricted'
    $probe = [Diagnostics.Process]::Start($start)
    $probe.WaitForExit()
    if ($probe.ExitCode) { throw "更新检查或模拟安装失败，退出码 $($probe.ExitCode)" }
    # 完整安装助手独立运行，等它写出收到的旧客户端进程号。
    for ($i = 0; $i -lt 100; $i++) {
        if (Test-Path -LiteralPath "$program\restart.txt") { break }
        Start-Sleep -Milliseconds 100
    }
    if (!(Test-Path -LiteralPath "$program\restart.txt")) { throw '未收到完整安装助手的回执' }
    $clientId, $helperId = [IO.File]::ReadAllText("$program\restart.txt").Split(',')
    if ($clientId -ne [string]$probe.Id) { throw '完整安装助手参数错误' }
    Get-Process -Id $helperId -ErrorAction SilentlyContinue | Wait-Process -Timeout 10
    Write-Output 'PASS: Restricted client checked, staged and launched the full installer stub'
} finally {
    if ([IO.Path]::GetDirectoryName($root) -eq $temp.TrimEnd('\') -and [IO.Path]::GetFileName($root) -cmatch '^sidera-policy-[a-f0-9]{32}$') {
        Remove-Item -LiteralPath $root -Recurse -Force
    }
}
