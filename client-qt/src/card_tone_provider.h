#pragma once

#include <QImageReader>
#include <QPainter>
#include <QQuickImageProvider>
#include <QUrl>
#include <algorithm>

namespace sidera {

// 按固定尺寸生成可由 Qt Quick 缓存的卡背、卡背叠层和断电灰阶终帧。
class CardToneProvider final : public QQuickImageProvider {
public:
    CardToneProvider() : QQuickImageProvider(QQuickImageProvider::Image) {}

    QImage requestImage(const QString& id, QSize* size, const QSize& requestedSize) override {
        const auto split = id.indexOf('/');
        if (split < 0) return {};
        const auto mode = id.left(split);
        const QUrl source(QUrl::fromPercentEncoding(id.mid(split + 1).toUtf8()));
        if (mode == "back" || mode == "cover") {
            auto image = readBack(source);
            if (size) *size = image.size();
            if (!image.isNull() && mode == "cover") applyCoverMask(image);
            return image;
        }
        if (mode != "power") return {};
        if (!source.isLocalFile()) return {};
        QImageReader reader(source.toLocalFile());
        const auto original = reader.size();
        if (size) *size = original;
        if (original.isValid() && requestedSize.isValid())
            reader.setScaledSize(original.scaled(requestedSize, Qt::KeepAspectRatio));
        auto image = reader.read().convertToFormat(QImage::Format_ARGB32);
        for (int y = 0; y < image.height(); ++y) {
            auto* row = reinterpret_cast<QRgb*>(image.scanLine(y));
            for (int x = 0; x < image.width(); ++x) {
                const QRgb pixel = row[x];
                const int r = qRed(pixel), g = qGreen(pixel), b = qBlue(pixel);
                const int gray = (24*r + 49*g + 9*b)/100;
                row[x] = qRgba(gray, gray, gray, qAlpha(pixel));
            }
        }
        return image;
    }

private:
    static QImage readBack(const QUrl& source) {
        QString path;
        if (source.scheme() == "qrc") path = ":" + source.path();
        else if (source.isLocalFile()) path = source.toLocalFile();
        else return {};
        QImageReader reader(path);
        const auto format = reader.format();
        if (format != "jpeg" && format != "png") return {};
        const QSize target(354, 508);
        const auto original = reader.size();
        if (original.isEmpty()) return {};
        reader.setAutoTransform(true);
        // 大图先按比例降采样，避免超宽图片按短边放大后耗尽内存。
        if (original.width() > 1024 || original.height() > 1024)
            reader.setScaledSize(original.scaled(1024, 1024, Qt::KeepAspectRatio));
        const auto sourceImage = reader.read();
        if (sourceImage.isNull()) return {};
        // 完整卡背与已知盖卡共用同一裁切。透明图片先铺深色底，避免透出下面的牌。
        QImage back(target, QImage::Format_ARGB32);
        back.fill(QColor("#070e22"));
        QPainter painter(&back);
        painter.setRenderHint(QPainter::SmoothPixmapTransform);
        QRect area(QPoint(), sourceImage.size().scaled(target, Qt::KeepAspectRatioByExpanding));
        area.moveCenter(back.rect().center());
        painter.drawImage(area, sourceImage);
        painter.end();
        return back;
    }

    static void applyCoverMask(QImage& image) {
        // 只调整卡背透明度，所有卡种共用一张叠层，底色由原卡面提供。
        const auto fade = [](double start, double end, double position) {
            const double t = std::clamp((position - start) / (end - start), 0.0, 1.0);
            return t*t*(3 - 2*t);
        };
        constexpr double frameTexture = 0.29, artTexture = 0.08;
        for (int y = 0; y < image.height(); ++y) {
            // 上沿较窄，保留更多标题栏。下沿过渡稍宽，方便辨认里侧状态。
            const double v = (y + 0.5) / image.height();
            const double vertical = fade(0.030, 0.096, v) * fade(0.035, 0.150, 1 - v);
            const double artBand = fade(0.11, 0.245, v) * fade(0.23, 0.39, 1 - v);
            auto* row = reinterpret_cast<QRgb*>(image.scanLine(y));
            for (int x = 0; x < image.width(); ++x) {
                const double u = (x + 0.5) / image.width();
                const double edge = std::min(u, 1 - u);
                // 插画主体少叠纹理，四周和上下文字区保留更多卡背线条。
                const double focus = artBand * (0.52 + 0.48 * fade(0.04, 0.28, edge));
                const double texture = frameTexture + (artTexture - frameTexture) * focus;
                const double opacity = 1 - (1 - texture) * vertical * fade(0.045, 0.170, edge);
                const QRgb p = row[x];
                row[x] = qRgba(qRed(p), qGreen(p), qBlue(p), qRound(qAlpha(p) * opacity));
            }
        }
    }
};

}
