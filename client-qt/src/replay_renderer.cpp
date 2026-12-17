#include "replay_video.h"
#include "client_controller.h"
#include "card_tone_provider.h"
#include "duel_audio.h"
#include "mp4_writer.h"
#include <QAnimationDriver>
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QSettings>
#include <cstdio>

namespace sidera {
using namespace video;
#ifdef Q_OS_WIN
namespace {
// 动画、录像与音效使用同一条时间轴，编码速度不影响成片速度。
class FrameClock final : public QAnimationDriver {
    qint64 time_=0;
public:
    qint64 elapsed() const override {return time_;}
    void tick(qint64 ms) {time_=ms;advanceAnimation();}
};
void report(int value) {
    std::printf("%d\n",value);
    std::fflush(stdout);
}
int encode(ClientController& client,const QString& path,int rate) {
    auto& session=client.duelSession();
    const int first=session.replayPosition()+1;
    const QSize size=rate<800000?QSize(960,540):QSize(1280,720);
    Mp4Writer writer;
    DuelAudio audio;
    if(!writer.open(path,size,rate) || !audio.startOffline())return EncoderError;
    QObject::connect(&session,&DuelSession::soundRequested,&audio,[&](const QString& name){audio.play(client.soundPaths(name));});
    FrameClock clock;
    clock.install();
    QQmlApplicationEngine engine;
    engine.addImageProvider("cardtone",new CardToneProvider);
    engine.rootContext()->setContextProperty("client",&client);
    engine.setInitialProperties({{"videoRendering",true},{"avatarLookupEnabled",false},{"width",1440},{"height",810}});
    engine.loadFromModule("Sidera.Client","Main");
    auto* window=qobject_cast<QQuickWindow*>(engine.rootObjects().value(0));
    if(!window)return LoadError;
    QCoreApplication::processEvents();
    session.setPresentationEnabled(true);
    qint64 due=first==1?0:500;
    int lastPercent=-1;
    for(qint64 frame=0;;++frame) {
        const qint64 ms=frame*1000/Mp4Writer::fps;
        // 帧间到期的动作在实际到期时启动，避免每一步都向上取整、累积误差。
        if(ms>=due && session.replayPosition()<session.replayLength()) {
            while(due<=ms && session.replayPosition()<session.replayLength()) {
                if(due>=clock.elapsed())clock.tick(due);
                QCoreApplication::processEvents();
                const int previous=session.replayPosition();
                const int delay=session.advanceVideoStep();
                if(delay<0)return LoadError;
                if(previous==session.replayPosition()) {
                    if(ms-due>10000)return TimedOut;
                    break;
                }
                due=clock.elapsed()+delay;
                QCoreApplication::processEvents();
            }
        }
        clock.tick(ms);
        QCoreApplication::processEvents();
        if(session.replayPosition()==session.replayLength() && ms>=due+1000)break;
        const auto image=window->grabWindow().scaled(size,Qt::IgnoreAspectRatio,Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32);
        if(!writer.append(image,audio.mixFrames(Mp4Writer::audioFrames)))return EncoderError;
        const int percent=qBound(0,99*(session.replayPosition()-first+1)/(session.replayLength()-first+1),99);
        if(lastPercent!=percent || frame%240==0){report(percent);lastPercent=percent;}
    }
    return writer.finish()?Ok:EncoderError;
}
}
#endif
int renderReplayVideo(const QStringList& args) {
#ifdef Q_OS_WIN
    if(args.size()!=8 || QFileInfo::exists("video.mp4"))return LoadError;
    QTemporaryDir profile;
    if(!profile.isValid())return OutputError;
    QCoreApplication::setOrganizationName("SRDS.Tests");
    QCoreApplication::setApplicationName("SideraVideo");
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat,QSettings::UserScope,profile.path());
    ClientController client;
    if(!client.loadResources(QUrl::fromLocalFile(args[2]),args[3],{}))return LoadError;
    QFile file("playback.bin");
    if(!file.open(QIODevice::ReadOnly) || file.size()>64*1024*1024)return LoadError;
    auto& session=client.duelSession();
    session.setReplaySpeed(args[7].toDouble());
    const int first=args[4].toInt(),last=args[5].toInt(),seat=args[6].toInt();
    if(!session.loadReplay(file.readAll()) || !session.prepareVideoRange(first,last,seat))return LoadError;
    // 先按真实事件时长估算码率，包括批量移卡、音轨和封装余量。
    qint64 duration=first==1?1000:1500;
    while(session.replayPosition()<last) {
        const auto wait=session.advanceVideoStep();
        if(wait<0)return LoadError;
        duration+=wait;
    }
    qint64 rate=qMin<qint64>(2400000,limit*7200/duration-96000);
    for(int attempt=0;attempt<3 && rate>=200000;++attempt) {
        QTemporaryDir stage(QDir::currentPath()+"/encode-XXXXXX");
        if(!stage.isValid())return OutputError;
        const auto path=stage.filePath("output.mp4");
        if(!session.prepareVideoRange(first,last,seat))return LoadError;
        const int result=encode(client,path,int(rate));
        if(result!=Ok)return result;
        const auto size=QFileInfo(path).size();
        if(size<=limit)return size>0 && QFile::rename(path,"video.mp4")?Ok:OutputError;
        rate=(rate+96000)*limit*85/(size*100)-96000;
    }
    return SizeError;
#else
    Q_UNUSED(args)
    return EncoderError;
#endif
}
}
