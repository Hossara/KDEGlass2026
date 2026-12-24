/*
    SPDX-FileCopyrightText: 2010 Fredrik Höglund <fredrik@kde.org>
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#include "glass_config.h"

#include "config-kwin.h"

#include "glassconfig.h"

#include <KPluginFactory>
#include <kwineffects_interface.h>

#include <QFormLayout>
#include <QHBoxLayout>
#include <QLabel>
#include <QSlider>
#include <QSpinBox>

K_PLUGIN_CLASS(KWin::GlassEffectConfig)

namespace KWin
{

GlassEffectConfig::GlassEffectConfig(QObject *parent, const KPluginMetaData &data)
    : KCModule(parent, data)
{
    struct Row
    {
        const char *entry;
        QString label;
        int minimum;
        int maximum;
        QString suffix;
    };
    const Row rows[] = {
        {"BlurStrength", QStringLiteral("Blur:"), 1, 15, {}},
        {"Refraction", QStringLiteral("Refraction:"), 0, 80, QStringLiteral(" px")},
        {"Bezel", QStringLiteral("Edge width:"), 2, 40, QStringLiteral(" px")},
        {"EdgeLight", QStringLiteral("Edge light:"), 0, 100, QStringLiteral(" %")},
        {"Dispersion", QStringLiteral("Colour fringing:"), 0, 60, QStringLiteral(" %")},
        {"Saturation", QStringLiteral("Saturation:"), 100, 300, QStringLiteral(" %")},
        {"NoiseStrength", QStringLiteral("Grain:"), 0, 40, {}},
    };

    auto form = new QFormLayout(widget());
    for (const Row &row : rows) {
        auto line = new QWidget(widget());
        auto layout = new QHBoxLayout(line);
        layout->setContentsMargins(0, 0, 0, 0);

        auto slider = new QSlider(Qt::Horizontal, line);
        slider->setRange(row.minimum, row.maximum);
        slider->setMinimumWidth(240);
        slider->setAccessibleName(row.label);

        // The "kcfg_" name binds the box to the setting of the same name.
        auto box = new QSpinBox(line);
        box->setObjectName(QLatin1String("kcfg_") + QLatin1String(row.entry));
        box->setRange(row.minimum, row.maximum);
        box->setSuffix(row.suffix);

        connect(slider, &QSlider::valueChanged, box, &QSpinBox::setValue);
        connect(box, &QSpinBox::valueChanged, slider, &QSlider::setValue);
        layout->addWidget(slider, 1);
        layout->addWidget(box);
        form->addRow(row.label, line);
    }

    GlassConfig::instance(KWIN_CONFIG);
    addConfig(GlassConfig::self(), widget());
}

void GlassEffectConfig::save()
{
    KCModule::save();

    OrgKdeKwinEffectsInterface interface(QStringLiteral("org.kde.KWin"),
                                         QStringLiteral("/Effects"),
                                         QDBusConnection::sessionBus());
    interface.reconfigureEffect(QStringLiteral("glass2026"));
}

} // namespace KWin

#include "glass_config.moc"

#include "moc_glass_config.cpp"
