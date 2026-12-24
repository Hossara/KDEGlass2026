#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 KDE Glass 2026 contributors
# SPDX-License-Identifier: GPL-2.0-or-later
"""Port the glass effect to a KWin release.

    port.py /path/to/kwin-6.8.0     writes  native/effect/kwin-6.8/

The effect is KWin's own blur with a different last step, so each supported
KWin series gets a copy of that series' blur source with the edits below
applied. An edit that no longer matches stops the port with an error.
"""
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent


def swap(text, old, new, count=1):
    found = text.count(old)
    if found != count:
        sys.exit(f"port.py: expected {count} match(es), found {found}:\n{old}")
    return text.replace(old, new)


def rename(text):
    text = text.replace("BlurEffectData", "GlassEffectData").replace("BlurRenderData", "GlassRenderData")
    text = re.sub(r"\bBlurEffect\b", "GlassEffect", text)
    text = text.replace("BlurConfig", "GlassConfig").replace("blurconfig.h", "glassconfig.h")
    text = text.replace('"blur.h"', '"glass.h"').replace("KWIN_BLUR", "KWIN_GLASS")
    text = text.replace(":/effects/blur/", ":/effects/glass2026/")
    text = text.replace('"kwin_effect_blur"', '"kwin_effect_glass2026"')
    return text.replace("moc_blur.cpp", "moc_glass.cpp")


def header(text):
    text = rename(text)
    text = swap(text, '#include "scene/item.h"\n', '#include "scene/borderradius.h"\n#include "scene/item.h"\n')
    text = swap(text, "    std::unique_ptr<BackgroundEffectItem> blurItem;\n",
                "    std::unique_ptr<BackgroundEffectItem> blurItem;\n\n"
                "    /// Outline of the pane, unless it is not a rounded rectangle\n"
                "    std::optional<BorderRadius> outline;\n")
    text = swap(text, "        int opacityLocation;\n    } m_roundedOnscreenPass;",
                "        int opacityLocation;\n        int glassLocation;\n        int grainLocation;\n"
                "    } m_roundedOnscreenPass;")
    return swap(text, "    int m_noiseStrength;\n",
                "    int m_noiseStrength;\n    float m_refraction;\n    float m_bezel;\n"
                "    float m_dispersion;\n    float m_edgeLight;\n")


def source(text):
    text = rename(text)
    text = swap(text, "Q_INIT_RESOURCE(blur)", "Q_INIT_RESOURCE(glass)")
    text = swap(text, '#include "glassconfig.h"\n', '#include "glassconfig.h"\n#include "glassshape.h"\n')
    text = text.replace("shaders/onscreen_rounded.frag", "shaders/glass.frag")

    line = '        m_roundedOnscreenPass.opacityLocation = m_roundedOnscreenPass.shader->uniformLocation("opacity");\n'
    text = swap(text, line, line + line.replace("opacity", "glass") + line.replace("opacity", "grain"))

    text = swap(text, "    m_noiseStrength = GlassConfig::noiseStrength();\n",
                "    m_noiseStrength = GlassConfig::noiseStrength();\n"
                "    m_refraction = GlassConfig::refraction();\n    m_bezel = GlassConfig::bezel();\n"
                "    m_dispersion = GlassConfig::dispersion() / 100.0;\n"
                "    m_edgeLight = GlassConfig::edgeLight() / 100.0;\n")

    # Work out the outline once per region change, not once per frame.
    text = swap(text, "        data.frame = frame;\n", """        data.frame = frame;
        data.outline.reset();
        QList<QRectF> rows;
        const auto shape = blurRegion(w);
        for (const auto &rect : shape.rects()) {
            rows.append(QRectF(rect.x(), rect.y(), rect.width(), rect.height()));
        }
        if (const auto radii = GlassShape::infer(rows)) {
            const auto &[topLeft, topRight, bottomRight, bottomLeft] = *radii;
            data.outline = BorderRadius(topLeft, topRight, bottomRight, bottomLeft);
        }
""")

    # The shader cuts the corners, so one quad replaces dozens of pixel rows.
    match = re.search(r"\n    const Q?Rect backgroundRect = ", text)
    if not match:
        sys.exit("port.py: backgroundRect not found")
    text = text[:match.start()] + """
    const BorderRadius windowRadius = w->window()->borderRadius();
    const bool isWindowFrame = !windowRadius.isNull();
    const bool isGlass = isWindowFrame || blurInfo.outline.has_value();
    if (!isWindowFrame && isGlass) {
        blurShape = decltype(blurShape)(blurShape.boundingRect());
    }
""" + text[match.start():]

    text = swap(text, "    if (const BorderRadius cornerRadius = w->window()->borderRadius(); !cornerRadius.isNull()) {\n",
                "    if (isGlass) {\n        const BorderRadius cornerRadius = isWindowFrame ? windowRadius : *blurInfo.outline;\n")
    text, hits = re.subn(r"        const (Q?RectF) nativeBox = (.*?);\n",
                         r"        const \1 nativeBox = !isWindowFrame ? \1(0, 0, scaledBackgroundRect.width(), scaledBackgroundRect.height()) : \2;\n",
                         text, flags=re.S)
    if hits != 1:
        sys.exit("port.py: nativeBox not found")
    line = "        m_roundedOnscreenPass.shader->setUniform(m_roundedOnscreenPass.opacityLocation, modulation);\n"
    text = swap(text, line, line + """
        const float bezel = std::max(1.0, std::min({m_bezel * viewport.scale(), nativeBox.width() * 0.5, nativeBox.height() * 0.5}));
        const float refraction = std::min({double(m_refraction), backgroundRect.width() * 0.5, backgroundRect.height() * 0.5});
        m_roundedOnscreenPass.shader->setUniform(m_roundedOnscreenPass.glassLocation, QVector4D(refraction, bezel, m_dispersion, m_edgeLight));
        m_roundedOnscreenPass.shader->setUniform(m_roundedOnscreenPass.grainLocation, m_noiseStrength / 255.0f);
""")
    # Grain is part of the glass shader already.
    return swap(text, "    if (m_noiseStrength > 0) {\n", "    if (m_noiseStrength > 0 && !isGlass) {\n")


def legacy(shader):
    """GLSL 1.10 / ES 1.00 variant, which KWin 6.6 still loads on old GPUs."""
    shader = shader.replace("#version 140\n", "#extension GL_OES_standard_derivatives : enable\n")
    shader = shader.replace("out vec4 fragColor;\n\n", "").replace("fragColor", "gl_FragColor")
    shader = re.sub(r"^in ", "varying ", shader, flags=re.M)
    return re.sub(r"\btexture\(", "texture2D(", shader)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    kwin = Path(sys.argv[1])
    blur = kwin / "src/plugins/blur"
    version = re.search(r'set\(PROJECT_VERSION "(\d+\.\d+)', (kwin / "CMakeLists.txt").read_text())
    if not version or not blur.is_dir():
        sys.exit(f"port.py: {kwin} is not a KWin source tree")
    out = HERE / f"kwin-{version[1]}"
    (out / "shaders").mkdir(parents=True, exist_ok=True)

    (out / "glass.h").write_text(header((blur / "blur.h").read_text()))
    (out / "glass.cpp").write_text(source((blur / "blur.cpp").read_text()))

    names = []
    for path in sorted((blur / "shaders").iterdir()):
        if path.name.startswith("onscreen_rounded") and path.suffix == ".frag":
            continue
        (out / "shaders" / path.name).write_text(path.read_text())
        names.append(path.name)
    glass = (HERE / "glass.frag").read_text()
    if (blur / "shaders/onscreen_rounded_core.frag").exists():
        shaders = {"glass_core.frag": glass, "glass.frag": legacy(glass)}
    else:
        shaders = {"glass.frag": glass}
    for name, text in shaders.items():
        (out / "shaders" / name).write_text(text)
        names.append(name)
    files = "".join(f"  <file>shaders/{name}</file>\n" for name in sorted(names))
    (out / "glass.qrc").write_text(
        f'<!DOCTYPE RCC><RCC version="1.0">\n<qresource prefix="/effects/glass2026/">\n{files}</qresource>\n</RCC>\n')
    print(f"wrote {out}")


main()
