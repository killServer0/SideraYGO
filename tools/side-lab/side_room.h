#pragma once
#include "client_controller.h"
#include <QTcpServer>
#include <QTcpSocket>
#include <QQuickWindow>
#include <QQuickItem>

class SideRoom final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QString replayName READ replayName NOTIFY changed)
public:
    SideRoom(sidera::ClientController& client,const QString& root,const QString& extra,
             const QString& scripts,const QString& profile);
    QString error() const {return error_;}
    bool busy() const {return engine_.busy() || starting_;}
    QString replayName() const {return replayName_;}
    Q_INVOKABLE bool start(int size,const QUrl& file,int opponent,bool third);
    Q_INVOKABLE void loadReplay(const QUrl& file);
    Q_INVOKABLE void respond(bool accept);
signals:
    void changed();
    void replayReady();
private:
    void advance();
    void game();
    bool fail(const QString& error);
    sidera::DuelSession& session_;
    sidera::DuelSession replay_;
    sidera::EngineService engine_;
    QTcpServer server_;
    QTcpSocket *peer_=nullptr;
    sidera::DeckList base_,sample_;
    QList<quint32> public_,recorded_[2];
    bool starting_=false,third_=false,joining_=false;
    QString error_,replayName_;
};

bool checkSideLab(QQuickWindow *window,SideRoom& room,sidera::ClientController& client,const QDir& data);
