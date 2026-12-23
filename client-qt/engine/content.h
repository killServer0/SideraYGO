#pragma once
#include <QString>
namespace sidera::engine {
bool checkEngine();
void loadContent(const QString& root,const QString& superPre,const QString& legacy,bool formal);
QString contentError();
void probeSynchro();
void probeSummon();
void shadowDuel();
void replay(const QString& file, const QString& output, const QString& playerRoot);
void practice(const QString& file, const QString& output);
void practiceStream(const QString& file, const QString& output);
}
