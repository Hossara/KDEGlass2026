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
 * Puts the list of pages in System Settings on a pane that floats in the
 * window and has the same background as the rest of it.
 *
 * The app paints its pages with the colour scheme, so it gets a variant of the
 * current one with a transparent background for lists and headers.
 *
 * Dolphin gets the same for its panels, and one background for the whole window.
 */
class GlassSidebar : public QObject
{
    Q_OBJECT

public:
    static bool isWanted();
    static bool isFileManager();

    GlassSidebar();
    ~GlassSidebar() override;

    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    void useScheme();
    void wrapSidebar();
    void wrapPanels();

    QPointer<QWidget> m_window;
    QPointer<QWidget> m_pane;
    QPointer<QWidget> m_list;
    QFileSystemWatcher m_globals;
    QTimer m_changed;
};
