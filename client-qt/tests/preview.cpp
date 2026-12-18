#include "card_tone_provider.h"
#include "client_controller.h"
#include <QDir>
#include <QFontInfo>
#include <QGuiApplication>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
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

    const bool home = args[2] == "home";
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
    std::unique_ptr<QObject> scene(component.create());
    auto *window = qobject_cast<QQuickWindow *>(scene.get());
    if (!window || window->isVisible()) {
        qWarning() << component.errors();
        return 3;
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
    QTimer::singleShot(1200, &app, [&] {
        const auto frame = window->grabWindow();
        if (frame.isNull() || frame.size() != window->size() * ratio || window->isVisible()
            || window->rendererInterface()->graphicsApi() != QSGRendererInterface::Direct3D11) {
            qWarning("Cannot render a full-resolution Direct3D 11 frame.");
            app.exit(4);
            return;
        }
        QDir out("build/preview");
        const auto base = out.absoluteFilePath(home ? QStringLiteral("home") : QStringLiteral("duel-%1").arg(code));
        bool ok = out.mkpath(".") && frame.save(base + ".png");
        qInfo().noquote() << "D3D11" << window->size() << "DPR" << ratio << frame.size() << base + ".png";
        if (!home) {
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
