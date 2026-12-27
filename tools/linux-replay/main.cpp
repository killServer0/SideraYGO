#include "client_controller.h"
#include "card_tone_provider.h"
#include "duel_audio.h"
#include "replay_frame_clock.h"
#include "replay_setup.h"
#include "replay_video.h"
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QSettings>
#include <QFile>
#include <QDir>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QTimer>
#include <cstdio>

namespace {
using namespace sidera;
using namespace sidera::video;
constexpr auto ffmpeg = "/usr/bin/ffmpeg";
constexpr qint64 budget = 28000000;
constexpr int fps = 30;
constexpr int sampleRate = 48000;
const QSize size(1280, 720);

bool load(ClientController &client) {
    const auto home = QDir(QCoreApplication::applicationDirPath()).absoluteFilePath("../resources");
    const auto root = QDir::cleanPath(home);
    QFile index(root + "/active.json");
    if (!index.open(QIODevice::ReadOnly) || index.size() > 16384) return false;
    const auto snapshot = QJsonDocument::fromJson(index.readAll()).object();
    for (const auto &key : {"snapshot", "superPreSnapshot", "replaySnapshot"}) {
        if (!QRegularExpression("^[0-9a-f]{64}\\z").match(snapshot[key].toString()).hasMatch()) return false;
    }
    if (!client.loadResources(QUrl::fromLocalFile(root + "/versions/" + snapshot["snapshot"].toString()),
                              root + "/super-pre/" + snapshot["superPreSnapshot"].toString(),
                              root + "/replay-scripts/" + snapshot["replaySnapshot"].toString())) return false;

    // 先去掉可选聊天尾段。只接受标准双人格式，不将上传文件当成客户端配置或脚本。
    QFile source("input.yrp");
    if (!source.open(QIODevice::ReadOnly) || source.size() > replayFileLimit) return false;
    auto bytes = source.readAll();
    if (!bytes.startsWith("yrp1") && !bytes.startsWith("yrp2")) return false;
    if (const auto clean = withoutReplayChat(bytes); !clean.isEmpty()) bytes = clean;
    QFile replay("duel.yrp");
    if (!replay.open(QIODevice::WriteOnly | QIODevice::NewOnly) || replay.write(bytes) != bytes.size()) return false;
    replay.close();
    auto *engine = qobject_cast<EngineService *>(client.engine());
    QEventLoop loop;
    bool ready = false;
    QObject::connect(engine, &EngineService::replayAvailable, &loop, [&] { ready = true; loop.quit(); });
    QObject::connect(engine, &EngineService::replayFailed, &loop, &QEventLoop::quit);
    QTimer::singleShot(75000, &loop, &QEventLoop::quit);
    if (!engine->openReplay(QUrl::fromLocalFile(QFileInfo(replay).absoluteFilePath()))) return false;
    if (engine->busy()) loop.exec();
    return ready && !client.duelSession().hasReplayChat();
}

// 节奏与 client-qt/src/replay_renderer.cpp 一致，Qt 负责牌桌和动效。
// FFmpeg 只接收渲染后的帧和离线混音，不直接读取用户上传的文件。
int encode(ClientController &client) {
    auto &session = client.duelSession();
    session.setReplaySpeed(1.5);
    const int last = session.replayLength();
    const auto reset = [&] { return session.prepareVideoRange(1, last, 0); };
    if (!reset()) return LoadError;
    qint64 duration = 1000;
    while (session.replayPosition() < last) {
        const auto delay = session.advanceVideoStep();
        if (delay < 0) return LoadError;
        duration += delay;
    }
    if (!reset()) return LoadError;

    const auto total = budget * 7000 / duration;
    const int sound = total > 400000 ? 96000 : 48000;
    const int rate = int(qMin<qint64>(4000000, total - sound));
    if (rate < 48000) return SizeError;
    QProcess video;
    video.setStandardErrorFile(QProcess::nullDevice());
    video.start(ffmpeg, {"-nostdin", "-loglevel", "error", "-f", "rawvideo", "-pixel_format", "bgra",
                        "-video_size", "1280x720", "-framerate", QString::number(fps), "-i", "pipe:0",
                        "-an", "-c:v", "libx264", "-threads", "2", "-preset", "veryfast", "-pix_fmt", "yuv420p",
                        "-b:v", QString::number(rate), "-maxrate", QString::number(rate),
                        "-bufsize", QString::number(rate * 2), "scene.mp4"});
    QFile pcm("effects.pcm");
    DuelAudio audio;
    if (!video.waitForStarted() || !pcm.open(QIODevice::WriteOnly | QIODevice::NewOnly) || !audio.startOffline())
        return EncoderError;
    QObject::connect(&session, &DuelSession::soundRequested, &audio,
                     [&](const QString &name) { audio.play(client.soundPaths(name)); });
    FrameClock clock;
    QQmlApplicationEngine scene;
    scene.addImageProvider("cardtone", new CardToneProvider);
    scene.rootContext()->setContextProperty("client", &client);
    scene.setInitialProperties({{"videoRendering", true}, {"avatarLookupEnabled", false},
                                {"width", size.width()}, {"height", size.height()}});
    scene.load(QUrl("qrc:/qml/Main.qml"));
    auto *window = qobject_cast<QQuickWindow *>(scene.rootObjects().value(0));
    if (!window) return LoadError;
    processFrameEvents();
    session.setPresentationEnabled(true);
    qint64 due = 0;
    qint64 frame = 0;
    for (;; ++frame) {
        const qint64 ms = frame * 1000 / fps;
        while (due <= ms && session.replayPosition() < last) {
            if (due >= clock.elapsed()) clock.tick(due);
            processFrameEvents();
            const int previous = session.replayPosition();
            const int delay = session.advanceVideoStep();
            if (delay < 0) return LoadError;
            if (previous == session.replayPosition()) {
                if (ms - due > 10000) return TimedOut;
                break;
            }
            due = clock.elapsed() + delay;
            processFrameEvents();
        }
        clock.tick(ms);
        processFrameEvents();
        if (session.replayPosition() == last && ms >= due + 1000) break;
        auto image = window->grabWindow();
        if (image.isNull()) return EncoderError;
        if (image.size() != size) image = image.scaled(size, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        image = std::move(image).convertToFormat(QImage::Format_RGB32);
        const auto samples = audio.mixFrames(sampleRate / fps);
        if (samples.isEmpty() || pcm.write(samples) != samples.size()
            || video.write(reinterpret_cast<const char *>(image.constBits()), image.sizeInBytes()) != image.sizeInBytes())
            return EncoderError;
        while (video.bytesToWrite() > image.sizeInBytes()) {
            if (!video.waitForBytesWritten(10000)) return EncoderError;
        }
    }
    video.closeWriteChannel();
    if (!pcm.flush()) return OutputError;
    pcm.close();
    if (!video.waitForFinished(30000) || video.exitStatus() != QProcess::NormalExit || video.exitCode() != 0)
        return EncoderError;
    // 先复制视频流。动画等待使实际时长超出估计时，只重压已完整绘制的画面。
    for (int attempt = 0; attempt < 2; ++attempt) {
        QStringList args{"-nostdin", "-loglevel", "error", "-protocol_whitelist", "file", "-i", "scene.mp4",
                         "-f", "s16le", "-ar", "48000", "-ac", "2", "-i", "effects.pcm"};
        if (!attempt) args << "-c:v" << "copy";
        else {
            const int retry = int(budget * 6400 * fps / (frame * 1000) - sound);
            if (retry < 48000) return SizeError;
            args << "-c:v" << "libx264" << "-threads" << "2" << "-preset" << "veryfast"
                 << "-b:v" << QString::number(retry) << "-maxrate" << QString::number(retry)
                 << "-bufsize" << QString::number(retry * 2);
        }
        args << "-c:a" << "aac" << "-b:a" << QString::number(sound) << "-movflags" << "+faststart" << "video.mp4";
        if (QProcess::execute(ffmpeg, args) != 0) return EncoderError;
        const auto bytes = QFileInfo("video.mp4").size();
        if (bytes > 0 && bytes <= budget) {
            std::printf("steps=%d frames=%lld speed=1.5\n", last, static_cast<long long>(frame));
            return Ok;
        }
        if (!QFile::remove("video.mp4")) return OutputError;
    }
    return SizeError;
}
}

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    QCoreApplication::setOrganizationName("SRDS");
    QCoreApplication::setApplicationName("SideraLinuxReplay");
    QSettings::setDefaultFormat(QSettings::IniFormat);
    ClientController client;
    return load(client) ? encode(client) : sidera::video::LoadError;
}
