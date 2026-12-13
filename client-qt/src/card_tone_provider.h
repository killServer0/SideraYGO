#pragma once

#include <QImageReader>
#include <QQuickImageProvider>
#include <QUrl>
#include <QPainter>

namespace sidera {

// 按固定尺寸生成可由 Qt Quick 缓存的卡背叠层和断电灰阶终帧。
class CardToneProvider final : public QQuickImageProvider {
public:
    CardToneProvider() : QQuickImageProvider(QQuickImageProvider::Image) {}

    QImage requestImage(const QString& id, QSize* size, const QSize& requestedSize) override {
        const bool cover = id.startsWith(QStringLiteral("cover/"));
        const auto prefix = cover ? QStringLiteral("cover/") : QStringLiteral("power/");
        if (!id.startsWith(prefix)) return {};
        auto path = id.mid(prefix.size());
        QColor rim;
        if (cover) {
            // 每种框色只需一张叠层，与具体卡图、显示大小和动画帧无关。
            if (path.indexOf('/') != 6) return {};
            rim = QColor::fromString("#" + path.left(6));
            if (!rim.isValid()) return {};
            path.remove(0, 7);
        }
        const QUrl source(QUrl::fromPercentEncoding(path.toUtf8()));
        if (!source.isLocalFile()) return {};
        QImageReader reader(source.toLocalFile());
        const auto original = reader.size();
        if (size) *size = original;
        if (original.isValid() && requestedSize.isValid())
            reader.setScaledSize(original.scaled(requestedSize, Qt::KeepAspectRatio));
        auto image = reader.read().convertToFormat(QImage::Format_ARGB32);
        if (cover) {
            if (!image.isNull()) applyCoverMask(image, rim);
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
    static void applyCoverMask(QImage& image, QColor rim) {
        // 按卡片的显示比例定位圆心和半径，不从卡背的亮度、颜色或图案推断边界。
        QPainter painter(&image);
        painter.scale(image.width()/354.0, image.height()/508.0);
        const QRect area(0, 0, 354, 508);
        QRadialGradient opening(QPointF(177, 254), 168);
        opening.setColorAt(0.66, Qt::white);
        opening.setColorAt(0.87, Qt::transparent);
        painter.setCompositionMode(QPainter::CompositionMode_DestinationOut);
        painter.fillRect(area, opening);

        // 框色在两侧渐隐，用相邻的细亮边和暗边同时适配深浅卡背。
        painter.setCompositionMode(QPainter::CompositionMode_SourceOver);
        QRadialGradient edge(QPointF(177, 254), 168);
        edge.setColorAt(0.62, Qt::transparent);
        rim.setAlpha(220);
        edge.setColorAt(0.77, rim);
        edge.setColorAt(0.80, rim.lighter(145));
        edge.setColorAt(0.815, rim.darker(180));
        rim.setAlpha(130);
        edge.setColorAt(0.84, rim);
        edge.setColorAt(0.96, Qt::transparent);
        painter.fillRect(area, edge);
    }
};

}
