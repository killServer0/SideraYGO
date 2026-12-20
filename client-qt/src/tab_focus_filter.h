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
        const bool shortcut = key->modifiers() & (Qt::ControlModifier | Qt::AltModifier | Qt::MetaModifier);
        // 松开前可能已按下其他修饰键，仍需结束临时查看。忽略长按产生的重复按放。
        if (!key->isAutoRepeat() && window->property("tabHeld").isValid()) {
            if (event->type() == QEvent::KeyRelease)
                window->setProperty("tabHeld", false);
            else if (key->key() == Qt::Key_Tab && key->modifiers() == Qt::NoModifier)
                window->setProperty("tabHeld", true);
        }
        return !shortcut;
    }
};

} // namespace sidera
