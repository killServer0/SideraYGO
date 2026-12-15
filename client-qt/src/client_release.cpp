#include "client_release.h"
#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QProcess>
#ifdef Q_OS_WIN
#include <qt_windows.h>
#endif

namespace sidera {
void checkClientRelease() {
#ifdef Q_OS_WIN
    // 只有发行包携带签名公钥和构建号。开发包不跟随公开发行渠道。
    const QDir program(QCoreApplication::applicationDirPath());
    if (!QFileInfo(program.filePath("release.json")).isFile()) return;
    wchar_t system[MAX_PATH];
    const auto length = GetSystemDirectoryW(system, MAX_PATH);
    if (!length || length >= MAX_PATH) return;
    QProcess helper;
    helper.setProgram(QString::fromWCharArray(system) + "/WindowsPowerShell/v1.0/powershell.exe");
    helper.setWorkingDirectory(program.path());
    helper.setArguments({"-NoLogo", "-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden",
                         "-File", QDir::toNativeSeparators(program.filePath("update-runtime.ps1"))});
    helper.setCreateProcessArgumentsModifier([](QProcess::CreateProcessArguments* args) {
        args->flags |= CREATE_NO_WINDOW;
    });
    if (!helper.startDetached()) qWarning("无法启动客户端更新检查，继续使用当前版本。");
#endif
}
}
