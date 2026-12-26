#include "side_room.h"
#include <QCoreApplication>
#include <QtCore/qtestsupport_core.h>

using namespace sidera;

// 仅由 --check 在离屏进程中调用。通过真实按钮提交，不操作桌面。
bool checkSideLab(QQuickWindow *window,SideRoom& room,ClientController& client,const QDir& data) {
    auto& session=client.duelSession();
    auto *editor=qobject_cast<DeckDocument *>(client.deckEditor());
    auto *panel=window->findChild<QQuickWindow *>("scenarioPanel");
    auto *dialog=window->findChild<QObject *>("deckEditorDialog");
    auto *waiting=window->findChild<QObject *>("sideWaiting");
    const auto fits=[&]{
        const auto *button=panel->findChild<QQuickItem *>("acceptSide");
        return button && panel->isVisible() && button->mapRectToScene(button->boundingRect()).bottom()<=panel->height()-16;
    };
    const auto click=[&](const char *name){
        auto *action=window->findChild<QObject *>(name);
        return action && action->property("enabled").toBool() && QMetaObject::invokeMethod(action,"click");
    };
    const auto restoreFirstDeck=[&]{
        const auto before=editor->data();
        auto *prompt=window->findChild<QObject *>("restoreSideDialog");
        return prompt && click("resetSideButton")
            && QTest::qWaitFor([&]{return prompt->property("opened").toBool();})
            && editor->data()==before && click("confirmSideRestore")
            && QTest::qWaitFor([&]{return !prompt->property("visible").toBool();});
    };
    const auto ready=[&](int round=2){
        return QTest::qWaitFor([&]{
            return !room.busy() && session.info().value("gameNumber").toInt()==round-1
                && session.siding() && !session.sideSubmitted() && dialog->property("visible").toBool();
        },8000);
    };
    const auto capture=[](QQuickWindow *target,const QString& file){
        QTest::qWait(160);
        return target->grabWindow().save(QDir(QCoreApplication::applicationDirPath()).filePath(file));
    };
    const auto size=[&](const char *zone){return editor->data().value(zone).toList().size();};
#define CHECK_STEP(expr) if(!(expr)){ qCritical() << "Side Lab failed:" << #expr << room.error() << session.error();return false; }
    CHECK_STEP(panel && dialog && editor && waiting && ready() && fits())
    CHECK_STEP(size("main")==40 && size("extra")==15 && size("side")==15)
    CHECK_STEP(session.matchOpponentCards().size()==10)
    auto *input=window->findChild<QQuickItem *>("chatInput");
    CHECK_STEP(input && input->isVisible() && input->isEnabled())
    input->setProperty("text",QStringLiteral("换备中"));
    CHECK_STEP(click("sendChatButton"))
    CHECK_STEP(QTest::qWaitFor([&]{return session.chatEntries().size()==1;}))
    CHECK_STEP(session.chatEntries().first().toMap().value("text")==QStringLiteral("换备中"))
    CHECK_STEP(capture(panel,"controls.png") && capture(window,"side.png"))
    const auto initial=editor->data();
    CHECK_STEP(editor->move(2,0,0) && !editor->sideValid() && !click("submitSideButton"))
    CHECK_STEP(editor->move(0,0,2) && editor->sideValid())
    const auto exchanged=editor->data();
    CHECK_STEP(click("submitSideButton") && session.sideSubmitted())
    CHECK_STEP(waiting->property("visible").toBool())
    CHECK_STEP(click("rejectSide") && ready() && exchanged==editor->data())
    CHECK_STEP(click("submitSideButton") && click("acceptSide") && ready(3))
    CHECK_STEP(exchanged==editor->data() && restoreFirstDeck() && initial==editor->data())
    CHECK_STEP(click("presetThird") && ready(3) && initial!=editor->data())
    CHECK_STEP(restoreFirstDeck() && initial==editor->data())
    window->resize(1100,760);
    CHECK_STEP(click("preset60") && ready() && size("main")==60)
    CHECK_STEP(click("many") && ready() && session.matchOpponentCards().size()==75)
    CHECK_STEP(capture(window,"dense.png"))
    CHECK_STEP(editor->move(2,0,0) && size("main")==61 && click("resetScene") && ready() && size("main")==60)
    CHECK_STEP(click("none") && ready() && session.matchOpponentCards().isEmpty())
    const auto decks=QDir(data.filePath("deck")).entryList({"*.ydk"},QDir::Files);
    CHECK_STEP(!decks.isEmpty())
    const auto file=QUrl::fromLocalFile(data.filePath("deck/"+decks.first()));
    DeckList expected;
    QString error;
    CHECK_STEP(DeckList::read(file,expected,error))
    CHECK_STEP(QMetaObject::invokeMethod(panel,"openDeck",Q_ARG(QVariant,QVariant(file))) && ready())
    CHECK_STEP(editor->data()==expected.data())
    const auto missing=QUrl::fromLocalFile(data.filePath("missing-deck.ydk"));
    CHECK_STEP(QMetaObject::invokeMethod(panel,"openDeck",Q_ARG(QVariant,QVariant(missing))))
    CHECK_STEP(!room.error().isEmpty() && panel->property("deck").toUrl()==file && editor->data()==expected.data())
    const auto replay=data.filePath("validation.yrp");
    if(QFileInfo::exists(replay)) {
        room.loadReplay(QUrl::fromLocalFile(replay));
        CHECK_STEP(QTest::qWaitFor([&]{return !room.replayName().isEmpty() || !room.error().isEmpty();},65000))
        CHECK_STEP(!room.replayName().isEmpty() && ready() && fits() && panel->property("opponent").toInt()==2)
        const auto first=session.matchOpponentCards().size();
        CHECK_STEP(QMetaObject::invokeMethod(panel,"opponentView",Q_ARG(QVariant,QVariant(3))) && ready())
        qInfo() << "Replay public counts:" << first << session.matchOpponentCards().size();
    } else qInfo("SKIP: no build/dev-data/validation.yrp");
    qInfo("SIDE-LAB PASS");
    return true;
}
