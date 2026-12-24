/*
    SPDX-FileCopyrightText: 2010 Fredrik Höglund <fredrik@kde.org>
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#pragma once

#include <KCModule>

namespace KWin
{

class GlassEffectConfig : public KCModule
{
    Q_OBJECT

public:
    explicit GlassEffectConfig(QObject *parent, const KPluginMetaData &data);

    void save() override;
};

} // namespace KWin
