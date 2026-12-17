#pragma once
#include <QImage>
#include <memory>

namespace sidera {
class Mp4Writer {
public:
    static constexpr int sampleRate=48000;
    Mp4Writer();
    ~Mp4Writer();
    bool open(const QString& path,QSize size,int bitrate,int fps,int maxQP);
    bool append(const QImage& frame,const QByteArray& pcm);
    bool finish();
private:
    struct Impl;
    std::unique_ptr<Impl> impl_;
};
}
