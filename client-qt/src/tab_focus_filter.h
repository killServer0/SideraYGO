#pragma once

#include <QKeyEvent>
#include <QQuickItem>
#include <QQuickWindow>

namespace sidera {

// 默认拦截焦点导航，只有显式配对的输入框允许相互切换。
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
        if (shortcut)
            return false;
        auto* focus = window->activeFocusItem();
        if (focus && event->type() == QEvent::KeyPress) {
            auto* target = focus->property("tabFocusTarget").value<QQuickItem*>();
            if (target && target->window() == window && target->isVisible() && target->isEnabled()) {
                const bool reverse = key->key() == Qt::Key_Backtab || key->modifiers().testFlag(Qt::ShiftModifier);
                target->forceActiveFocus(reverse ? Qt::BacktabFocusReason : Qt::TabFocusReason);
            }
        }
        return true;
    }
};

} // namespace sidera
