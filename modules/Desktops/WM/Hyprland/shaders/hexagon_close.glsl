#version 320 es
// @duration 1.0
precision highp float;

// Hexagon, ported from Burn My Windows (Simon Schneegans, GPL-3.0-or-later):
// https://github.com/Schneegans/Burn-My-Windows/blob/main/resources/shaders/hexagon.frag
// The window breaks into glowing hexagonal tiles that shrink away (close) or
// grow back together (open). Effect settings are the extension's defaults.

in vec2 v_texcoord;
out vec4 fragColor;
uniform sampler2D tex;

uniform float progress;      // 0 -> 1 over the animation
uniform float seed;          // per window
uniform vec2  surface_size;  // px of the texture being sampled
uniform vec4  window_rect;   // the window's part of it, normalised

const bool  FOR_OPENING       = false;
const float SCALE             = 3.0;
const float LINE_WIDTH        = 2.0;
const vec4  LINE_COLOR        = vec4(200.0 / 255.0, 1.0, 1.0, 0.5);
const vec4  GLOW_COLOR        = vec4(20.0 / 255.0, 80.0 / 255.0, 1.0, 0.5);
const bool  ADDITIVE_BLENDING = true;

vec2 hash22(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973));
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.xx + p3.yz) * p3.zy);
}

// Simplex noise, MIT License, Copyright © 2013 Inigo Quilez
float simplex2D(vec2 p) {
  const float K1 = 0.366025404;
  const float K2 = 0.211324865;
  vec2 i  = floor(p + (p.x + p.y) * K1);
  vec2 a  = p - i + (i.x + i.y) * K2;
  float m = step(a.y, a.x);
  vec2 o  = vec2(m, 1.0 - m);
  vec2 b  = a - o + K2;
  vec2 c  = a - 1.0 + 2.0 * K2;
  vec3 h  = max(0.5 - vec3(dot(a, a), dot(b, b), dot(c, c)), 0.0);
  vec3 n  = h * h * h * h *
           vec3(dot(a, -1.0 + 2.0 * hash22(i + 0.0)), dot(b, -1.0 + 2.0 * hash22(i + o)),
                dot(c, -1.0 + 2.0 * hash22(i + 1.0)));
  return 0.5 + 0.5 * dot(n, vec3(70.0));
}

// xy: cell-relative coords, z: distance to the closest edge, w: glow (distance to center)
vec4 getHexagons(vec2 p) {
  float edgeLength = sqrt(4.0 / 3.0);
  vec2 scale = vec2(3.0 * edgeLength, 2.0);
  vec2 a    = mod(p, scale) - scale * 0.5;
  vec2 aAbs = abs(a);
  vec2 b    = mod(p + scale * 0.5, scale) - scale * 0.5;
  vec2 bAbs = abs(b);
  float distA = max(aAbs.x / edgeLength + aAbs.y * 0.5, aAbs.y);
  float distB = max(bAbs.x / edgeLength + bAbs.y * 0.5, bAbs.y);
  float dist  = 1.0 - min(distA, distB);
  float glow  = min(dot(a, a), dot(b, b)) / 1.5;
  vec2 cellCoords = distA < distB ? a : b;
  return vec4(cellCoords, dist, glow);
}

// The window's texture at window-local coords (0..1 across the window), straight alpha.
vec4 getInputColor(vec2 local) {
  if (any(lessThan(local, vec2(0.0))) || any(greaterThan(local, vec2(1.0))))
    return vec4(0.0);
  vec4 color = texture(tex, window_rect.xy + local * window_rect.zw);
  if (color.a > 0.0) color.rgb /= color.a;
  return color;
}

void main() {
  // On close the texture is a snapshot of the whole monitor; work in the window's own space.
  vec2 local = (v_texcoord - window_rect.xy) / window_rect.zw;
  vec2 size  = surface_size * window_rect.zw;

  float p = FOR_OPENING ? 1.0 - progress : progress;

  // Smooth noise so not every tile moves at the same time.
  float noise = simplex2D(local + vec2(seed * 17.0, seed * 31.0));
  p = clamp(mix(noise - 1.0, noise + 1.0, p), 0.0, 1.0);

  // The glow fades in over the first half, the tiles shrink in the second.
  float glowProgress = smoothstep(0.0, 1.0, clamp(p / 0.5, 0.0, 1.0));
  float tileProgress = smoothstep(0.0, 1.0, clamp((p - 0.5) / 0.5, 0.0, 1.0));

  vec2 texScale = 0.1 * size / SCALE;
  vec4 hex      = getHexagons(local * texScale);

  vec4 oColor = vec4(0.0);

  if (tileProgress < hex.z) {
    // Shrink the tiles by offsetting the lookup towards the cell's edge.
    vec2 lookupOffset = tileProgress * hex.xy / texScale / (1.0 - tileProgress);
    oColor = getInputColor(local + lookupOffset);

    vec4 glow = GLOW_COLOR;
    vec4 line = LINE_COLOR;
    glow.a *= pow(hex.w, 20.0) * 10.0 + pow(hex.w, 10.0) * 5.0 + pow(hex.w, 2.0) * 0.5;
    line.a *= 1.0 - smoothstep(LINE_WIDTH * 0.02 * 0.5, LINE_WIDTH * 0.02, hex.z);
    glow.a *= glowProgress;
    line.a *= glowProgress;
    glow *= oColor.a;
    line *= oColor.a;

    if (ADDITIVE_BLENDING) {
      oColor.rgb += glow.rgb * glow.a;
      oColor.rgb += line.rgb * line.a;
    } else {
      oColor.rgb = mix(oColor.rgb, glow.rgb, glow.a);
      oColor.rgb = mix(oColor.rgb, line.rgb, line.a);
    }
  }

  // Back to premultiplied alpha, as Hyprland blends.
  fragColor = vec4(oColor.rgb * oColor.a, oColor.a);
}
