#pragma once

#include <QImageReader>
#include <QQuickAsyncImageProvider>
#include <QThread>
#include <QThreadPool>
#include <QUrl>
#include <atomic>

namespace sidera {

// 已落盘的高清图独立解码，避免整副卡组在 Qt Quick 的文件加载队列里逐张等待。
class CardPictureProvider final : public QQuickAsyncImageProvider {
    class Response final : public QQuickImageResponse {
    public:
        void cancel() override { cancelled_ = true; }
        QQuickTextureFactory* textureFactory() const override {
            return image_.isNull() ? nullptr : QQuickTextureFactory::textureFactoryForImage(image_);
        }
        void decode(const QString& id, QSize target) {
            const QUrl url(QUrl::fromPercentEncoding(id.toUtf8()));
            if (!cancelled_ && url.isLocalFile()) {
                QImageReader reader(url.toLocalFile(), "webp");
                const auto original = reader.size();
                if (!original.isEmpty() && original.width() <= 1600 && original.height() <= 2400) {
                    if (target.width() > 0 && target.height() <= 0)
                        target.setHeight(original.height());
                    if (!target.isEmpty())
                        reader.setScaledSize(original.scaled(target, Qt::KeepAspectRatio));
                    image_ = reader.read();
                }
            }
            emit finished();
        }
    private:
        std::atomic_bool cancelled_{false};
        QImage image_;
    };
public:
    CardPictureProvider() {
        pool_.setMaxThreadCount(qBound(1, QThread::idealThreadCount() / 2, 4));
    }
    QQuickImageResponse* requestImageResponse(const QString& id, const QSize& size) override {
        auto* response = new Response;
        pool_.start([response, id, size] { response->decode(id, size); });
        return response;
    }
private:
    QThreadPool pool_;
};

}
