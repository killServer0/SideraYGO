#include "client_release.h"
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>
#ifdef Q_OS_WIN
#include <qt_windows.h>
#endif

namespace sidera {
ClientRelease::ClientRelease() {
    connect(&helper_, &QProcess::readyReadStandardOutput, this, &ClientRelease::readOutput);
    connect(&helper_, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        completed(code == 0 && status == QProcess::NormalExit);
    });
    connect(&helper_, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) completed(false);
    });
}

QString ClientRelease::installedNotes() const {
    QFile file(QDir(QCoreApplication::applicationDirPath()).filePath("release-notes.txt"));
    if (!file.open(QIODevice::ReadOnly) || file.size() > 16384) return {};
    return QString::fromUtf8(file.readAll()).trimmed();
}

void ClientRelease::setPhase(const QString& phase) {
    phase_ = phase;
    emit changed();
}

void ClientRelease::check() {
#ifdef Q_OS_WIN
    // 只有发行包携带签名公钥和构建号。开发包不跟随公开发行渠道。
    const QDir program(QCoreApplication::applicationDirPath());
    if (!QFileInfo(program.filePath("release.json")).isFile()) return;
    wchar_t system[MAX_PATH];
    const auto length = GetSystemDirectoryW(system, MAX_PATH);
    if (!length || length >= MAX_PATH) return;
    helper_.setProgram(QString::fromWCharArray(system) + "/WindowsPowerShell/v1.0/powershell.exe");
    helper_.setWorkingDirectory(program.path());
    helper_.setCreateProcessArgumentsModifier([](QProcess::CreateProcessArguments* args) {
        args->flags |= CREATE_NO_WINDOW;
    });
    checkNow();
#endif
}

void ClientRelease::checkNow() {
    if(!enabled() || !phase_.isEmpty() || helper_.state()!=QProcess::NotRunning)return;
    build_=0;
    notes_.clear();
    checkResult_.clear();
    run(true);
}

void ClientRelease::checkAfterEngineFailure() {
    // 同一段脚本重复失败时不反复启动助手。手动检查不受此间隔影响。
    if(!phase_.isEmpty() || (failureCheck_.isValid() && failureCheck_.elapsed()<60000))return;
    failureCheck_.start();
    checkNow();
}

void ClientRelease::run(bool checkOnly) {
    QStringList args{"-NoLogo", "-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden",
                     "-File", QDir::toNativeSeparators(helper_.workingDirectory() + "/update-runtime.ps1")};
    if (checkOnly) args << "-CheckOnly";
    else args << "-ExpectedBuild" << QString::number(build_);
    helper_.setArguments(args);
    output_.clear();
    step_ = received_ = total_ = 0;
    emit progressChanged();
    setPhase(checkOnly ? "checking" : "installing");
    helper_.start();
}

void ClientRelease::readOutput() {
    // QProcess 的读取边界可能落在一行中间。最终结果仍必须是进程正常退出前的末行。
    const auto start = output_.lastIndexOf('\n') + 1;
    output_ += helper_.readAllStandardOutput();
    if (phase_ != "installing") return;
    static const QRegularExpression progress(R"(^SIDERA_PROGRESS=([0-3]),([0-9]{1,12}),([0-9]{1,12})$)");
    for (auto begin = start; ; ) {
        const auto end = output_.indexOf('\n', begin);
        if (end < 0) break;
        const auto match = progress.match(QString::fromLatin1(output_.mid(begin, end - begin)).trimmed());
        begin = end + 1;
        if (!match.hasMatch()) continue;
        const auto step = match.captured(1).toInt();
        const auto done = match.captured(2).toLongLong();
        const auto total = match.captured(3).toLongLong();
        if (step < step_ || done > total || (step && total)
            || (!step && (done < received_ || (total_ && total != total_)))) continue;
        step_ = step;
        received_ = done;
        total_ = total;
        emit progressChanged();
    }
}

void ClientRelease::completed(bool successful) {
    const bool checking = phase_ == "checking";
    readOutput();
    const auto output = QString::fromLatin1(output_).trimmed();
    // 助手可输出维护日志，只接受最后一行的明确结果。无更新也是正常退出。
    static const QRegularExpression result(R"((?:^|\n)SIDERA_(AVAILABLE|READY)=([1-9][0-9]*)$)");
    const auto match = result.match(output);
    const int target = match.captured(2).toInt();
    if (successful && target > 0) {
        if (match.captured(1) == "AVAILABLE") {
            // 助手验签后用 ASCII 行传递 UTF-8，避免 Windows PowerShell 控制台代码页影响中文。
            notes_.clear();
            const auto lines = output.left(match.capturedStart()).trimmed();
            const auto line = lines.mid(lines.lastIndexOf('\n') + 1);
            if (line.startsWith("SIDERA_NOTES=") && line.size() <= 21861) {
                const auto bytes = QByteArray::fromBase64(line.mid(13).toLatin1(), QByteArray::AbortOnBase64DecodingErrors);
                if (bytes.size() <= 16384 && bytes.isValidUtf8()) notes_ = QString::fromUtf8(bytes).trimmed();
            }
            build_ = target;
            setPhase("available");
            return;
        }
        if (!checking && target == build_) {
            setPhase("ready");
            return;
        }
    }
    if(checking)checkResult_=successful && output.isEmpty()?"current":"error";
    if (!successful) qWarning("客户端更新助手未完成。");
    setPhase(checking || (successful && output.isEmpty()) ? "" : "failed");
}

void ClientRelease::install() {
    if (phase_ == "available" || phase_ == "failed") run(false);
}

void ClientRelease::dismiss() {
    if (phase_ == "available" || phase_ == "failed" || phase_ == "ready") setPhase({});
}

void ClientRelease::restart() {
    if (phase_ != "ready" || restart_) return;
    restart_ = true;
    QCoreApplication::exit(0);
}

bool ClientRelease::launchUpdated() const {
    // 从当前版本目录回到固定入口，和玩家双击使用同一个版本指针。
    QDir root(helper_.workingDirectory());
    if (!root.cdUp() || root.dirName() != "versions" || !root.cdUp()
        || root.dirName() != "sideraygo-portable" || !root.cdUp() || !root.cdUp()) return false;
    return QProcess::startDetached(root.filePath("SideraYGO.exe"), {}, root.absolutePath());
}
}
