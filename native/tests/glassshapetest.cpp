/*
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#include "glassshape.h"

#include <QBitmap>
#include <QPainter>
#include <QPainterPath>
#include <QRegion>
#include <QTest>

static QList<QRectF> rows(const QRegion &region)
{
    QList<QRectF> result;
    for (const QRect &rect : region) {
        result << QRectF(rect);
    }
    return result;
}

/// Rasterised like Plasma does it: the opaque pixels of a mask.
static QRegion rounded(QSize size, qreal radius)
{
    QImage image(size + QSize(20, 20), QImage::Format_ARGB32_Premultiplied);
    image.fill(Qt::transparent);
    QPainter painter(&image);
    painter.setRenderHint(QPainter::Antialiasing);
    painter.setBrush(Qt::black);
    painter.setPen(Qt::NoPen);
    painter.drawRoundedRect(QRectF(QPointF(10, 10), size), radius, radius);
    painter.end();
    return QRegion(QBitmap::fromImage(image.createAlphaMask()));
}

class GlassShapeTest : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void roundedRect_data()
    {
        QTest::addColumn<int>("radius");
        for (int radius : {0, 6, 10, 14, 18, 20, 26, 30}) {
            QTest::addRow("%d", radius) << radius;
        }
    }
    void roundedRect()
    {
        QFETCH(int, radius);
        const auto shape = GlassShape::infer(rows(rounded({420, 60}, radius)));
        QVERIFY(shape);
        for (qreal found : *shape) {
            QVERIFY2(std::abs(found - radius) <= std::max(2.0, radius * 0.15), qPrintable(QString::number(found)));
        }
    }
    void titleBar()
    {
        // Rounded at the top, square at the bottom.
        const QRegion bar = rounded({500, 80}, 14) & QRect(10, 10, 500, 36);
        const auto shape = GlassShape::infer(rows(bar));
        QVERIFY(shape);
        QVERIFY(std::abs((*shape)[0] - 14) <= 2);
        QVERIFY(std::abs((*shape)[1] - 14) <= 2);
        QCOMPARE((*shape)[2], 0.0);
        QCOMPARE((*shape)[3], 0.0);
    }
    void rejectsOtherShapes()
    {
        QVERIFY(!GlassShape::infer({}));
        QVERIFY(!GlassShape::infer({QRectF(0, 0, 4, 4)}));
        QVERIFY(!GlassShape::infer(rows(QRegion(0, 0, 100, 40) + QRegion(200, 0, 100, 40))));
        QVERIFY(!GlassShape::infer(rows(QRegion(0, 0, 200, 40) + QRegion(0, 40, 60, 200))));
    }
};

QTEST_MAIN(GlassShapeTest)
#include "glassshapetest.moc"
