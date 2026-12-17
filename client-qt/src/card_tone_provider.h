#pragma once

#include <QImageReader>
#include <QPainter>
#include <QQuickImageProvider>
#include <QUrl>
#include <algorithm>
#include <cmath>

namespace sidera {

// 按固定尺寸生成可由 Qt Quick 缓存的卡背、无效卡面和断电灰阶终帧。
class CardToneProvider final : public QQuickImageProvider {
public:
    CardToneProvider() : QQuickImageProvider(QQuickImageProvider::Image) {}

    QImage requestImage(const QString& id, QSize* size, const QSize& requestedSize) override {
        const auto split = id.indexOf('/');
        if (split < 0) return {};
        const auto mode = id.left(split);
        const QUrl source(QUrl::fromPercentEncoding(id.mid(split + 1).toUtf8()));
        if (mode == "back" || mode == "cover" || mode == "xyzCover") {
            auto image = readBack(source);
            if (size) *size = image.size();
            if (!image.isNull() && mode != "back") applyCoverMask(image, mode == "xyzCover");
            return image;
        }
        if (mode != "power" && mode != "negated") return {};
        if (!source.isLocalFile()) return {};
        QImageReader reader(source.toLocalFile());
        const auto original = reader.size();
        if (size) *size = original;
        if (original.isValid() && requestedSize.isValid())
            reader.setScaledSize(original.scaled(requestedSize, Qt::KeepAspectRatio));
        auto image = reader.read().convertToFormat(QImage::Format_ARGB32);
        if (mode == "negated") {
            applyNegation(image);
            return image;
        }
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
    static void applyNegation(QImage& image) {
        // 以卡宽为单位，四边等宽。冷灰中心保留明暗，暗色卡框的窄边稍亮。
        const int w = image.width(), h = image.height();
        for (int y = 0; y < h; ++y) {
            auto* row = reinterpret_cast<QRgb*>(image.scanLine(y));
            const int vertical = std::min(y, h - 1 - y);
            for (int x = 0; x < w; ++x) {
                const QRgb p = row[x];
                const double luma = (0.27*qRed(p) + 0.61*qGreen(p) + 0.12*qBlue(p)) / 255;
                const double t = std::clamp(1.08*luma - 0.04, 0.0, 1.0);
                const double d = (std::min({x, w - 1 - x, vertical}) + 0.5) / w;
                const double red = d < 0.17 ? std::min(1.0, 1.48*std::pow(1 - d/0.17, 2.1)) : 0;
                const double rim = (1.06 - 0.46*t) * std::max(0.0, 1 - std::abs(d - 0.025)/0.012);
                const auto channel = [red, rim](double center, double edge, double highlight) {
                    return std::clamp(qRound(center + red*(edge - center) + rim*highlight), 0, 255);
                };
                row[x] = qRgba(channel(13 + 200*t, 124 + 90*t, 61),
                               channel(20 + 199*t, 24 + 60*t, 68),
                               channel(31 + 196*t, 42 + 53*t, 62), qAlpha(p));
            }
        }
    }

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

    static void applyCoverMask(QImage& image, bool fieldXyz) {
        // 只调整卡背透明度，底色由原卡面提供。
        const auto fade = [](double start, double end, double position) {
            const double t = std::clamp((position - start) / (end - start), 0.0, 1.0);
            return t*t*(3 - 2*t);
        };
        constexpr double frameTexture = 0.29, artTexture = 0.08;
        for (int y = 0; y < image.height(); ++y) {
            const double v = (y + 0.5) / image.height();
            // 超量黑框与深色卡背接近，横放时让两端的卡背盖住卡名、阶级和效果栏。
            const double vertical = fieldXyz
                ? fade(0.075, 0.265, v) * fade(0.125, 0.395, 1 - v)
                : fade(0.030, 0.096, v) * fade(0.035, 0.150, 1 - v);
            const double artBand = fade(0.11, 0.245, v) * fade(0.23, 0.39, 1 - v);
            auto* row = reinterpret_cast<QRgb*>(image.scanLine(y));
            for (int x = 0; x < image.width(); ++x) {
                const double u = (x + 0.5) / image.width();
                const double edge = std::min(u, 1 - u);
                // 插画主体少叠纹理，四周和上下文字区保留更多卡背线条。
                const double focus = artBand * (0.52 + 0.48 * fade(0.04, 0.28, edge));
                const double texture = frameTexture + (artTexture - frameTexture) * focus;
                const double horizontal = fieldXyz ? fade(0.070, 0.235, edge) : fade(0.045, 0.170, edge);
                const double opacity = 1 - (1 - texture) * vertical * horizontal;
                const QRgb p = row[x];
                row[x] = qRgba(qRed(p), qGreen(p), qBlue(p), qRound(qAlpha(p) * opacity));
            }
        }
    }
};

}
