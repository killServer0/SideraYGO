#pragma once

#include <QKeyEvent>
#include <QQuickWindow>

namespace sidera {

// 在 Qt Quick 把按键交给当前控件前拦截焦点导航，弹窗也沿用同一规则。
class TabFocusFilter final : public QObject {
public:
    explicit TabFocusFilter(QObject* app) : QObject(app) {
        app->installEventFilter(this);
    }

private:
    bool eventFilter(QObject* receiver, QEvent* event) override {
        if (event->type() != QEvent::KeyPress || !qobject_cast<QQuickWindow*>(receiver))
            return false;
        const auto* key = static_cast<QKeyEvent*>(event);
        return (key->key() == Qt::Key_Tab || key->key() == Qt::Key_Backtab)
            && !(key->modifiers() & (Qt::ControlModifier | Qt::AltModifier | Qt::MetaModifier));
    }
};

} // namespace sidera
