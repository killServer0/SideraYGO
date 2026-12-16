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
        if (event->type() != QEvent::KeyPress && event->type() != QEvent::KeyRelease)
            return false;
        auto* window = qobject_cast<QQuickWindow*>(receiver);
        const auto* key = static_cast<QKeyEvent*>(event);
        if (!window || (key->key() != Qt::Key_Tab && key->key() != Qt::Key_Backtab))
            return false;
        const bool pressed = event->type() == QEvent::KeyPress;
        const bool shortcut = key->modifiers() & (Qt::ControlModifier | Qt::AltModifier | Qt::MetaModifier);
        // 松开时即使组合键已改变，也要结束展开。过滤系统长按产生的重复松开事件。
        if (!key->isAutoRepeat() && (!pressed || !shortcut)
            && window->metaObject()->indexOfProperty("tabHeld") >= 0)
            window->setProperty("tabHeld", pressed);
        return !shortcut;
    }
};

} // namespace sidera
