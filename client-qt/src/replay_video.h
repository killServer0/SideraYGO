#pragma once
#include <QProcess>
#include <QTemporaryDir>
#include <QTimer>
#include <QUrl>
#include <memory>

namespace sidera {
namespace video {
inline constexpr qint64 limit=30000000;
enum Result { Ok, LoadError, EncoderError, SizeError, OutputError, TimedOut };
void processFrameEvents();
}
class ClientController;

class ReplayVideo final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(int progress READ progress NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(QUrl folder READ folder NOTIFY changed)
public:
    explicit ReplayVideo(ClientController& client,QString movies={},QString program={});
    ~ReplayVideo() override;
    bool busy() const {return bool(job_);}
    int progress() const {return progress_;}
    QString error() const {return error_;}
    QUrl result() const {return result_;}
    QUrl folder() const {return result_.adjusted(QUrl::RemoveFilename);}
    Q_INVOKABLE void start(int first,int last,double speed);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void clearError();
signals:
    void changed();
private:
    void complete(int code);
    ClientController& client_;
    QProcess process_;
    QTimer timeout_;
    std::unique_ptr<QTemporaryDir> job_;
    QString movies_,program_,baseName_,error_;
    QUrl result_;
    int progress_=0;
    bool cancelled_=false;
};
int renderReplayVideo(const QStringList& args);
}
