// SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick

// Loads Plasma's task manager library, see tools/build.py. The import itself is
// reported as failed because the library is not a QML module, which is fine:
// from then on its types are known.
import "status"

QtObject {}
