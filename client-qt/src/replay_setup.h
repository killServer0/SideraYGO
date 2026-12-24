#pragma once
#include <QByteArray>
#include <QHash>
#include <QUuid>
#include <QJsonArray>
#include <functional>
#include <QString>
#include <QVector>

namespace sidera {
// 录像库和引擎共用标准单人 YRP 的开局数据。只有播放时才消费后面的响应。
using ReplayCardIds=QHash<quint32,quint32>;
ReplayCardIds loadReplayCardIds(const QString& directory);
// 联机和录像的私有询问、区域刷新数量不同，只按双方可见的事件定位。
struct ChatAnchor {
    int turn=0,phase=0,kind=4,ordinal=0;
    QHash<int,int> occurrences;
    bool advance(int event);
    quint64 key() const;
};
struct ReplayGame {
    QUuid match;
    int number=0;
};
QByteArray attachReplayChat(QByteArray replay,const QJsonArray& chat,ReplayGame game={});
QByteArray withoutReplayChat(const QByteArray& replay);
struct ReplaySetup {
    QJsonArray chat;
    ReplayGame game;
    quint32 magic, seed, startTime, options;
    quint32 seeds[8]{};
    QString first, second;
    int lp, hand, draw;
    QVector<quint32> decks[2][2];
    QByteArray actions;
    QList<quint32> resolveCardIds(const ReplayCardIds& ids,const std::function<bool(quint32)>& exists);
};
ReplaySetup readReplaySetup(const QString& file,QByteArray* source=nullptr);
}
