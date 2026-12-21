#include "card_tone_provider.h"
#include "client_controller.h"
#include <QDir>
#include <QFontInfo>
#include <QGuiApplication>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQmlPropertyMap>
#include <QQuickItem>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QScreen>
#include <QSettings>
#include <QTemporaryDir>
#include <QTimer>
#include <cstdio>
#include <cstdlib>
#include <memory>

// 仅用于本进程。若将来的 QML 意外请求显示顶层窗口，在显示前退出。
class NoShow final : public QObject {
    bool eventFilter(QObject *object, QEvent *event) override {
        if (event->type() == QEvent::Show && qobject_cast<QWindow *>(object)) {
            std::fputs("Preview refused a visible window.\n", stderr);
            std::_Exit(5);
        }
        return false;
    }
};

int main(int argc, char **argv) {
    if (argc != 5) return 2;
    qInstallMessageHandler([](QtMsgType, const QMessageLogContext &, const QString &message) {
        std::fprintf(stderr, "%s\n", message.toUtf8().constData());
    });
    QGuiApplication app(argc, argv);
    NoShow guard;
    app.installEventFilter(&guard);
    const auto args = app.arguments();
    if (args.size() != 5 || app.platformName() != "windows"
        || QQuickWindow::graphicsApi() != QSGRendererInterface::Direct3D11) {
        qWarning("Windows Direct3D 11 is required for desktop previews.");
        return 2;
    }
    QCoreApplication::addLibraryPath(args[4]);
    QTemporaryDir profile;
    if (!profile.isValid()) return 2;
    QCoreApplication::setOrganizationName("SRDS.Tests");
    QCoreApplication::setApplicationName("SideraPreview");
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, profile.path());
    QQuickStyle::setStyle("Basic");

    const bool startup = args[2] == "startup";
    const bool home = startup || args[2] == "home";
    const bool phase = args[2] == "phase";
    const bool dice = args[2] == "dice";
    const auto code = args[3].toUInt();
    sidera::ClientController client;
    if (!client.loadData(QUrl::fromLocalFile(args[1]))) return 2;
    if (home) client.enableHome();
    else client.inspectCode(code);

    QQmlEngine engine;
    engine.addImageProvider("cardtone", new sidera::CardToneProvider);
    engine.rootContext()->setContextProperty("client", &client);
    QQmlComponent component(&engine);
    // 从本地加载实际客户端组件，构造时就覆盖 visible，不显示后再隐藏。
    component.setData("import QtQuick\nMain { visible: false; avatarLookupEnabled: false }",
                      QUrl::fromLocalFile(QDir("client-qt/qml").absoluteFilePath("Preview.qml")));
    std::unique_ptr<QObject> scene(component.createWithInitialProperties({{"startupAnimation", startup}}));
    auto *window = qobject_cast<QQuickWindow *>(scene.get());
    if (!window || window->isVisible()) {
        qWarning() << component.errors();
        return 3;
    }
    if (phase) {
        auto *field = window->findChild<QQuickItem *>("duelField");
        auto *control = window->findChild<QQuickItem *>("duelInteraction");
        if (!field || !control) return 3;
        field->setProperty("live", true);
        field->setProperty("turn", 4);
        field->setProperty("phase", 4);
        control->setProperty("phaseName", QStringLiteral("主要阶段 1"));
        const QVariantList options{QVariantMap{{"index",0},{"phase",8},{"label",QStringLiteral("进入战斗阶段")}},
                                   QVariantMap{{"index",1},{"phase",512},{"label",QStringLiteral("结束回合")}}};
        const QVariantMap request{{"serial",1},{"message",11},{"options",options}};
        auto *session = new QQmlPropertyMap(control);
        session->insert("request",request);
        session->insert("info",QVariantMap{});
        session->insert("error",QString{});
        control->setProperty("session",QVariant::fromValue(session));
    }
    auto *screen = app.primaryScreen();
    window->setScreen(screen);
    window->create();
    auto size = screen->availableGeometry().size();
    size.rheight() -= window->frameMargins().top();
    window->resize(size);
    // Qt 6.8 的隐藏窗口按物理像素分配画布，但只按逻辑尺寸绘制场景。
    // 在场景图栅格化之前补上缩放，保留布局、字体和每个控件的逻辑尺寸。
    const auto ratio = window->devicePixelRatio();
    window->contentItem()->setTransformOrigin(QQuickItem::TopLeft);
    window->contentItem()->setScale(ratio);
    if (startup) {
        QDir out("build/preview");
        if (!out.mkpath(".")) return 3;
        // 播放时只取帧，结束后再压缩高分屏 PNG，避免编码阻塞下一帧解码。
        QList<QImage> frames;
        QTimer sample;
        QObject::connect(&sample, &QTimer::timeout, window, [&] {
            const auto stage = frames.size();
            if (stage < 3) {
                auto *movie = window->findChild<QQuickItem *>("startupLogo");
                if (!movie) return;
                const int count = movie->property("frameCount").toInt();
                const int index = movie->property("currentFrame").toInt();
                if (count < 2 || (stage == 1 && index < count * 3 / 5) || (stage == 2 && index < count - 1)) return;
            } else if (stage == 3) {
                auto *logo = window->findChild<QQuickItem *>("startupWordmark");
                if (!logo || logo->parentItem()->property("travel").toReal() < 0.45) return;
            } else if (window->property("startupAnimation").toBool()) return;
            const auto frame = window->grabWindow();
            if (frame.size() != window->size() * ratio || window->isVisible()
                || window->rendererInterface()->graphicsApi() != QSGRendererInterface::Direct3D11) {
                app.exit(4);
                return;
            }
            frames.append(frame);
            if (frames.size() == 5) app.exit(0);
        });
        sample.start(16);
        QTimer::singleShot(6000, &app, [&] { app.exit(4); });
        const int result = app.exec();
        if (result || frames.size() != 5) return 4;
        for (int i = 0; i < frames.size(); ++i)
            if (!frames[i].save(out.filePath(QStringLiteral("startup-%1.png").arg(i)))) return 4;
        return 0;
    }
    // 隐藏窗口不连续渲染。先初始化场景图，让属性徽记等 Canvas 在取图前完成绘制。
    for (int ms : {600, 750, 900, 1050})
        QTimer::singleShot(ms, &app, [&] { window->grabWindow(); });
    QTimer::singleShot(1200, &app, [&] {
        if (dice) {
            auto *surface = window->findChild<QQuickItem *>("duelAnimations");
            QDir out("build/preview");
            if (!surface || !out.mkpath(".")) { app.exit(4); return; }
            for (int player : {0, 1}) {
                const QVariantList values = player ? QVariantList{1,2,3,4,5} : QVariantList{3,6,1};
                const QVariantMap event{{"kind","dice"},{"player",player},{"values",values},{"duration",1050}};
                if (!QMetaObject::invokeMethod(surface,"play",Q_ARG(QVariant,QVariant(event)))) {
                    app.exit(4); return;
                }
                // 同一回调内前一组可能仍在等待延迟销毁，取刚创建的那一组。
                const auto rolls = surface->findChildren<QQuickItem *>("diceRoll");
                if (rolls.isEmpty() || !rolls.last()->isVisible()) { app.exit(4); return; }
                auto *roll = rolls.last();
                const auto base = out.filePath(player ? "dice-red" : "dice-blue");
                // 起跳时从落点左边飞入，裁图保留两侧各一颗骰子的余量。
                const auto edge = roll->property("edge").toReal();
                const auto rect = roll->mapRectToScene(roll->boundingRect().adjusted(-edge,0,edge,0)).toAlignedRect();
                for (double progress : {0.16, 0.72}) {
                    roll->setProperty("progress", progress);
                    window->grabWindow(); // 先完成阴影画布和贴图上传。
                    const auto shot = window->grabWindow();
                    if (window->isVisible() || shot.size() != window->size() * ratio
                        || window->rendererInterface()->graphicsApi() != QSGRendererInterface::Direct3D11
                        || !shot.rect().contains(rect)
                        || !shot.copy(rect).save(base + (progress < 0.5 ? "-flight.png" : "-result.png"))
                        || (progress > 0.5 && !shot.save(base + ".png"))) {
                        app.exit(4); return;
                    }
                }
                qInfo() << "D3D11" << window->size() << "DPR" << ratio << base;
                roll->setVisible(false);
            }
            app.exit(0);
            return;
        }
        const auto frame = window->grabWindow();
        if (frame.isNull() || frame.size() != window->size() * ratio || window->isVisible()
            || window->rendererInterface()->graphicsApi() != QSGRendererInterface::Direct3D11) {
            qWarning("Cannot render a full-resolution Direct3D 11 frame.");
            app.exit(4);
            return;
        }
        QDir out("build/preview");
        const auto base = out.absoluteFilePath(home ? QStringLiteral("home") : phase ? QStringLiteral("phase") : QStringLiteral("duel-%1").arg(code));
        bool ok = out.mkpath(".") && frame.save(base + ".png");
        qInfo().noquote() << "D3D11" << window->size() << "DPR" << ratio << frame.size() << base + ".png";
        if (!home) {
            if (phase) {
                auto *field = window->findChild<QQuickItem *>("duelField");
                const auto rect = field->mapRectToScene(field->boundingRect());
                const auto strip = QRectF(rect.left(),rect.center().y()-rect.height()*0.18,
                                          rect.width(),rect.height()*0.28).toAlignedRect();
                ok = ok && frame.copy(strip).save(base + "-strip.png");
                // 隐藏窗口没有持续渲染的动画帧，逐个送入真实播报并定格在入场结束处。
                auto *banner = window->findChild<QQuickItem *>("duelBanner");
                if (!banner) { app.exit(4); return; }
                for (int p : {1,4,8}) {
                    const QVariantMap event{{"kind","banner"},{"style","phase"},{"phase",p},{"turn",4},
                        {"turnPlayer",p==1 ? 1 : 0},{"previousPhase",p==1 ? 0 : 2},
                        {"text",p==1 ? QStringLiteral("抽卡阶段") : QStringLiteral("主要阶段 1")}};
                    ok = ok && QMetaObject::invokeMethod(banner,"play",Q_ARG(QVariant,QVariant(event)));
                    banner->setProperty("slide",0);
                    banner->setOpacity(1);
                    ok = ok && window->grabWindow().copy(strip).save(base + QStringLiteral("-%1.png").arg(p));
                }
            }
            auto *panel = window->findChild<QQuickItem *>("cardInformationPanel");
            if (!panel || !panel->isVisible()) {
                app.exit(4);
                return;
            }
            const auto rect = panel->mapRectToScene(panel->boundingRect()).toAlignedRect();
            ok = ok && frame.rect().contains(rect) && frame.copy(rect).save(base + "-detail.png");
            for (auto name : {"detailName", "cardEffectText"}) {
                if (auto *item = panel->findChild<QObject *>(name))
                    qInfo() << name << QFontInfo(item->property("font").value<QFont>()).family();
            }
        }
        app.exit(ok ? 0 : 4);
    });
    return app.exec();
}
