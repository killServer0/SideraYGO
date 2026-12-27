#include "content.h"
#include <QCoreApplication>

unsigned int enable_log = 0;

int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    const auto args = app.arguments();
    auto option = [&](const QString &name) {
        const auto i = args.indexOf(name);
        return i > 0 ? args.value(i + 1) : QString{};
    };
    if (!args.contains("--replay") || option("--output").isEmpty()) return 2;
    try {
        sidera::engine::loadContent(option("--data"), option("--super-pre"),
                                    option("--replay-scripts"), args.contains("--formal"));
        sidera::engine::replay(option("--replay"), option("--output"), option("--player-root"));
        return 0;
    } catch (const std::exception &) {
        // 与 EngineService 约定一致，用退出码触发内置的历史版本回退。
        return 2;
    }
}
