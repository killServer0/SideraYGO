#pragma once
#include <QObject>
#include <QProcess>
#include <QTemporaryDir>
#include <QTimer>
#include <QDeadlineTimer>
#include <QPointer>
#include "replay_scripts.h"
#include "replay_events.h"
#include "duel_session.h"
namespace sidera {
class PracticeProbe;
class EngineService : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool canTakeOverReplay READ canTakeOverReplay NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(bool engineUpdateReady READ engineUpdateReady NOTIFY engineUpdateChanged)
    Q_PROPERTY(bool hosting READ hosting NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY changed)
    Q_PROPERTY(bool specialPracticeReplay READ specialPracticeReplay NOTIFY changed)
    Q_PROPERTY(bool canSavePractice READ canSavePractice NOTIFY changed)
    Q_PROPERTY(bool hasPracticeUndo READ hasPracticeUndo NOTIFY changed)
    Q_PROPERTY(bool hasPracticeReplay READ hasPracticeReplay NOTIFY changed)
    Q_PROPERTY(QVariantList openingCodes READ openingCodes NOTIFY openingCodesChanged)
    Q_PROPERTY(QVariantList openingInstances READ openingInstances NOTIFY openingCodesChanged)
    Q_PROPERTY(bool fixedOpening READ fixedOpening NOTIFY changed)
public:
    explicit EngineService(DuelSession& session,QObject* parent=nullptr);
    ~EngineService() override;
    void watchEngineUpdates(const QString& programDirectory);
    void setReplayPreparation(QThread* thread);
    bool engineUpdateReady() const { return !pendingEngine_.isEmpty(); }
    Q_INVOKABLE bool applyEngineUpdate();
    void setPlayerRoot(const QString& root){playerRoot_=root;}
    Q_INVOKABLE bool saveCleanReplay(const QUrl& directory);
    QString replayCachePath() const {return work_.filePath("playback.bin");}
    QString replayFileName() const {return replaySource_.fileName();}
    QString superPreRoot() const {return superPre_;}
    void setDataRoot(const QString& root,const QString& superPre={},const QString& replayScripts={}) {
        root_=root;superPre_=superPre;replayScripts_=replayScripts;
    }
    bool busy() const{return busy_;}
    bool hosting() const{return hosting_;}
    QString error() const{return error_;}
    QString status() const{return status_;}
    bool canUndo() const{return !busy_ && session_.practiceMode() && !practiceCheckpoints_.isEmpty();}
    bool canSavePractice() const{return !busy_ && session_.practiceMode() && !practiceReplay_.isEmpty();}
    bool hasPracticeUndo() const{return session_.practiceMode() && !practiceCheckpoints_.isEmpty();}
    bool hasPracticeReplay() const{return session_.practiceMode() && !practiceReplay_.isEmpty();}
    Q_INVOKABLE bool savePracticeReplay(const QUrl& file);
    Q_INVOKABLE bool startPractice(const QVariantMap& deck);
    Q_INVOKABLE bool startCustomPractice(const QVariantMap& deck,const QVariantList& opening);
    Q_INVOKABLE bool restartCurrentPractice();
    Q_INVOKABLE bool retrySameDeal();
    Q_INVOKABLE QVariantMap currentPracticeDeck() const {return session_.practiceMode()?practiceDeck_:QVariantMap{};}
    QVariantList openingCodes() const {return openingCodes_;}
    QVariantList openingInstances() const {return openingInstances_;}
    bool fixedOpening() const {return practiceDeck_.contains("opening");}
    Q_INVOKABLE bool addOpponentHand(quint32 code);
    bool specialPracticeReplay() const {return practiceReplay_.startsWith("SYPR1\n");}
    Q_INVOKABLE bool undoPractice();
    Q_INVOKABLE void stopPractice();
    bool canTakeOverReplay() const;
    Q_INVOKABLE bool takeOverReplay();
    Q_INVOKABLE bool swapTakeoverView();
    Q_INVOKABLE bool returnToReplay();
    Q_INVOKABLE bool openReplay(const QUrl& file);
    Q_INVOKABLE bool hostRoom(int port,const QString& nickname,const QString& room,const QString& password,const QVariantMap& settings);
    Q_INVOKABLE void cancel();
signals:
    void engineUpdateChanged();
    void engineFailed();
    void changed();
    void openingCodesChanged();
    void replayAvailable(const QUrl& file);
    void replayFailed(const QString& detail);
private:
    QString programDirectory_,pendingEngine_;
    PracticeProbe* probe_=nullptr;
    void presentPractice(const QByteArray& cache,const QList<QByteArray>& sums={});
    bool runPractice(bool reset,bool animateOpening=false);
    bool beginPractice(const QVariantMap& deck,const QVariantList* opening);
    QByteArray practiceReplay_;
    ReplayEvents practiceEvents_;
    QUrl replaySource_;
    QString superPre_,replayScripts_;
    QList<QStringList> replayAttempts_;
    void tryReplay();
    bool clearReplayOutput();
    bool loadRecordedEvents();
    void prepareReplayHistory();
    QList<replayScripts::Overlay> replayOverlays_;
    QPointer<QThread> replayPreparation_;
    QDeadlineTimer replayBudget_;
    quint64 replayGeneration_=0;
    bool historyPending_=false;
    QVariantMap practiceDeck_,takeoverInfo_;
    QList<QByteArray> takeoverPrefix_;
    QList<QPair<int,int>> replayDecisions_;
    QStringList replayArguments_;
    int takeoverResponse() const;
    bool retryTakeover();
    int takeoverReturnPosition_=0,takeoverReturnView_=0;
    double takeoverReturnSpeed_=1;
    QVariantList openingCodes_, openingInstances_;
    QList<QByteArray> practiceResponses_;
    struct Checkpoint {int responses,additions;};
    QList<Checkpoint> practiceCheckpoints_;
    QList<QPair<int,quint32>> handAdditions_;
    quint32 practiceSeed_=0;
    bool practiceJob_=false,practiceReset_=false,practiceOpening_=false;
    void launch(const QStringList& arguments);
    void publishResult();
    DuelSession& session_;
    QProcess process_;
    QTemporaryDir work_;
    QTimer deadline_;
    QString root_,playerRoot_,error_,status_,nickname_,room_,password_;
    QVariantMap settings_;
    QByteArray stdout_,stderr_;
    int port_=0;
    bool busy_=false,hosting_=false,ready_=false,replayJob_=false,cancelled_=false;
};
}
