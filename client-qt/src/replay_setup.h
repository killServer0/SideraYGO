#pragma once
#include <QByteArray>
#include <QString>
#include <QVector>

namespace sidera {
// 录像库和引擎共用标准单人 YRP 的开局数据。只有播放时才消费后面的响应。
struct ReplaySetup {
    quint32 magic, seed, startTime, options;
    quint32 seeds[8]{};
    QString first, second;
    int lp, hand, draw;
    QVector<quint32> decks[2][2];
    QByteArray actions;
};
ReplaySetup readReplaySetup(const QString& file);
}
