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
        auto *movie = window->findChild<QQuickItem *>("startupLogo");
        QDir out("build/preview");
        if (!movie || !out.mkpath(".")) return 3;
        // 按实际解码进度抓帧，避免高分屏首次绘制的开销改变取样位置。
        QTimer sample;
        QObject::connect(&sample, &QTimer::timeout, movie, [&, stage = 0]() mutable {
            const int count = movie->property("frameCount").toInt();
            const int index = movie->property("currentFrame").toInt();
            if (count < 2 || (stage == 1 && index < count * 3 / 5) || (stage == 2 && index < count - 1)) return;
            const auto frame = window->grabWindow();
            if (frame.size() != window->size() * ratio || window->isVisible()
                || window->rendererInterface()->graphicsApi() != QSGRendererInterface::Direct3D11
                || !frame.save(out.filePath(QStringLiteral("startup-%1.png").arg(stage)))) {
                app.exit(4);
                return;
            }
            if (++stage == 3) app.exit(0);
        });
        sample.start(16);
        QTimer::singleShot(6000, &app, [&] { app.exit(4); });
        return app.exec();
    }
    QTimer::singleShot(1200, &app, [&] {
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
