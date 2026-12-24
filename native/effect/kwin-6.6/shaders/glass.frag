#extension GL_OES_standard_derivatives : enable

// Final pass of the glass effect. It replaces KWin's "onscreen_rounded" pass:
// the same dual Kawase upsample, sampled through a rounded lens, plus edge
// light and grain. Everything happens in one draw call.

#include "sdf.glsl"

uniform sampler2D texUnit;
uniform mat4 colorMatrix;
uniform float offset;
uniform vec2 halfpixel;
uniform vec4 box;
uniform vec4 cornerRadius;
uniform float opacity;
uniform vec4 glass; // refraction (logical px), bezel (device px), dispersion, edge light
uniform float grain;

varying vec2 uv;
varying vec2 vertex;

float hash(vec2 p)
{
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

// Frosted grain: fine speckle over a softer two pixel layer, centred on zero.
float frost(vec2 p)
{
    vec2 cell = floor(p * 0.5);
    vec2 t = fract(p * 0.5);
    t = t * t * (3.0 - 2.0 * t);
    float soft = mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), t.x),
                     mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), t.x), t.y);
    return soft * 0.6 + hash(p + 17.0) * 0.4 - 0.5;
}

float edge(vec2 p)
{
    return sdfRoundedBox(p, box.xy, box.zw, cornerRadius);
}

void main(void)
{
    float f = edge(vertex);
    // Stay just inside the pane's own antialiased corners, so nothing shines out behind them.
    float rim = sdfRoundedBox(vertex, box.xy, box.zw, cornerRadius + 1.5 * step(0.5, cornerRadius));
    float coverage = 1.0 - clamp(0.5 + rim / max(fwidth(rim), 0.0001), 0.0, 1.0);

    // 0 on the flat part of the pane, 1 at its very edge.
    float depth = clamp(1.0 + f / glass.y, 0.0, 1.0);
    vec2 normal = vec2(0.0);
    vec2 bend = vec2(0.0);
    if (depth > 0.0) {
        normal = vec2(edge(vertex + vec2(1.0, 0.0)) - edge(vertex - vec2(1.0, 0.0)),
                      edge(vertex + vec2(0.0, 1.0)) - edge(vertex - vec2(0.0, 1.0)));
        normal /= max(length(normal), 0.0001);
        // Slope of a quarter-circle bezel. Light is pulled inwards, so samples
        // never leave the area that was copied from the screen.
        float slope = 1.0 - sqrt(max(1.0 - depth * depth, 0.0));
        // The intermediate texture is half size: one logical pixel == halfpixel.
        bend = -normal * vec2(1.0, -1.0) * halfpixel * glass.x * slope;
    }

    vec2 p = uv + bend;
    vec4 sum = texture2D(texUnit, p + vec2(-halfpixel.x * 2.0, 0.0) * offset);
    sum += texture2D(texUnit, p + vec2(-halfpixel.x, halfpixel.y) * offset) * 2.0;
    sum += texture2D(texUnit, p + vec2(0.0, halfpixel.y * 2.0) * offset);
    sum += texture2D(texUnit, p + vec2(halfpixel.x, halfpixel.y) * offset) * 2.0;
    sum += texture2D(texUnit, p + vec2(halfpixel.x * 2.0, 0.0) * offset);
    sum += texture2D(texUnit, p + vec2(halfpixel.x, -halfpixel.y) * offset) * 2.0;
    sum += texture2D(texUnit, p + vec2(0.0, -halfpixel.y * 2.0) * offset);
    sum += texture2D(texUnit, p + vec2(-halfpixel.x, -halfpixel.y) * offset) * 2.0;
    vec4 color = sum / 12.0;

    if (depth > 0.0 && glass.z > 0.0) {
        // Blue bends more than red. One extra tap each, only along the bezel.
        float red = texture2D(texUnit, uv + bend * (1.0 - glass.z)).r;
        float blue = texture2D(texUnit, uv + bend * (1.0 + glass.z)).b;
        color.rb = mix(color.rb, vec2(red, blue), depth);
    }

    color = color * colorMatrix;

    if (depth > 0.0 && glass.w > 0.0) {
        // Light from the top left, with a weaker reflection opposite to it.
        float facing = dot(normal, vec2(-0.55, -0.835));
        float glint = facing > 0.0 ? facing * facing : facing * facing * 0.45;
        color.rgb += glass.w * (0.10 * depth * depth + 0.50 * glint * smoothstep(0.80, 1.0, depth));
    }
    if (grain > 0.0) {
        // The frosted texture; it also hides banding in smooth gradients.
        color.rgb += frost(floor(gl_FragCoord.xy)) * grain;
    }

    gl_FragColor = vec4(clamp(color.rgb, 0.0, max(1.0, color.a)), color.a) * opacity * coverage;
}
