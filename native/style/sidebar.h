/*
    SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#pragma once

#include <QFileSystemWatcher>
#include <QObject>
#include <QPointer>
#include <QTimer>

class QWidget;

/**
 * Turns the main window of System Settings into glass, with the list of pages
 * on a pane that floats in it.
 *
 * The app paints its pages with the colour scheme, so it gets a variant of the
 * current one with a transparent background for lists and headers. What is
 * behind them is painted here instead.
 */
class GlassSidebar : public QObject
{
    Q_OBJECT

public:
    static bool isWanted();

    GlassSidebar();
    ~GlassSidebar() override;

    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    void useScheme();
    void wrapSidebar();

    QPointer<QWidget> m_window;
    QPointer<QWidget> m_pane;
    QFileSystemWatcher m_globals;
    QTimer m_changed;
};
