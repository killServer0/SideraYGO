#include "card_tone_provider.h"
#include <QDir>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QTimer>

int main(int argc, char** argv) {
    QGuiApplication app(argc, argv);
    app.setOrganizationName("SideraTools");
    app.setApplicationName("SideraSizeLab");
    QQuickStyle::setStyle("Basic");
    const QDir output(app.applicationDirPath());
    const QDir repo(output.absoluteFilePath("../.."));
    const auto pictures = repo.absoluteFilePath("build/dev-data/pics");
    const bool check = app.arguments().contains("--check");
    QQmlApplicationEngine engine;
    engine.addImageProvider("cardtone", new sidera::CardToneProvider);
    auto* context = engine.rootContext();
    context->setContextProperty("labChecking", check);
    context->setContextProperty("labOutput", output.absolutePath());
    context->setContextProperty("labPictures", QDir(pictures).entryList({"*.jpg"}, QDir::Files));
    engine.load(QUrl::fromLocalFile(repo.absoluteFilePath("tools/size-lab/Lab.qml")));
    if (engine.rootObjects().isEmpty()) return 2;
    if (check) QTimer::singleShot(30000, &app, [] { QCoreApplication::exit(3); });
    return app.exec();
}
