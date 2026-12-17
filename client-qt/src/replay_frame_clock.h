#pragma once
#include <QAbstractAnimation>
#include <QAnimationDriver>

namespace sidera::video {
// 离屏编码按成片时间推进。没有活动动画时，Qt 会让统一计时器休眠，
// 下次启动可能把空档算进新动画，导致攻击或结算在第一帧直接结束。
class FrameClock final : public QAnimationDriver {
    class ContinuousTick final : public QAbstractAnimation {
        int duration() const override {return -1;}
        void updateCurrentTime(int) override {}
    } continuous_;
    qint64 time_=0;
public:
    FrameClock() {install();continuous_.start();}
    ~FrameClock() override {continuous_.stop();uninstall();}
    qint64 elapsed() const override {return time_;}
    void tick(qint64 ms) {time_=ms;advanceAnimation();}
};
}
