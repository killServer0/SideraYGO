#pragma once
#include <QByteArray>
#include <QHash>
#include <QUuid>
#include <QJsonArray>
#include <QJsonObject>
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
enum class ReplayOrigin { Unknown, Ordinary, Arena, Practice };
struct ReplayGame {
    QUuid match;
    int number=0;
};
QByteArray attachReplayChat(QByteArray replay,const QJsonArray& chat,ReplayGame game={},const QJsonObject& room={});
QByteArray withoutReplayChat(const QByteArray& replay);
// 专用练习录像在原始响应流之前记录加牌。下标包含机器人自动回答。
struct HandAddition {
    int response;
    quint32 code;
};
constexpr int maxPracticeAdditions=4096;
struct ReplaySetup {
    ReplayOrigin origin=ReplayOrigin::Unknown;
    bool practice=false;
    QVector<HandAddition> additions;
    int openingCount(int seat) const {return practice && seat==1 ? 0 : hand;}
    QJsonArray chat;
    QJsonObject room;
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
