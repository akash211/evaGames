// Gradient-map recolouring for skin and hair (ARCHITECTURE 4.4). Same maths as tools/assets/recolor.py and
// lib/engine/avatar/recolor.dart (CPU fallback):
//   Y = luma(rgb); src = source palette at Y (painted colour), dst = target palette at Y
//   out = dst * (1 + detail * (rgb / src - 1))       skin: detail 1 (= rgb * dst / src), hair: detail 0.5
// The region map says where: R = skin, G = hair, B = lashes/brows (darken only, by the skin's luma ratio).
// Drawn 1:1 into an offscreen image (Picture.toImage), so FlutterFragCoord is the layer's pixel position.
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uAllHair;   // 1: the whole layer is hair (hairstyle parts), no region map needed
uniform sampler2D uImage;
uniform sampler2D uRegion;
uniform sampler2D uSkinSrc;
uniform sampler2D uSkinDst;
uniform sampler2D uHairSrc;
uniform sampler2D uHairDst;

out vec4 fragColor;

const vec3 LUMA = vec3(0.299, 0.587, 0.114);
const float SKIN_DETAIL = 1.0;
const float HAIR_DETAIL = 0.5;

// texel centres: index = y * 255, linear between neighbours (a macro: SkSL can't pass samplers to functions)
#define PAL(p, y) texture(p, vec2((clamp(y, 0.0, 1.0) * 255.0 + 0.5) / 256.0, 0.5)).rgb

vec3 remap(vec3 rgb, vec3 src, vec3 dst, float detail) {
  return clamp(dst * (1.0 + detail * (rgb / max(src, vec3(1.0 / 255.0)) - 1.0)), 0.0, 1.0);
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  vec4 c = texture(uImage, uv);
  vec3 rgb = c.rgb / max(c.a, 0.002);  // images are premultiplied (one exit only: see flutter#190809)
  vec3 reg = uAllHair > 0.5 ? vec3(0.0, 1.0, 0.0) : texture(uRegion, uv).rgb;
  float y = dot(rgb, LUMA);
  vec3 ss = PAL(uSkinSrc, y);
  vec3 sd = PAL(uSkinDst, y);
  vec3 o = mix(rgb, remap(rgb, ss, sd, SKIN_DETAIL), reg.r);
  float k = min(1.0, dot(sd, LUMA) / max(dot(ss, LUMA), 1.0 / 255.0));
  o = mix(o, rgb * k, reg.b);
  o = mix(o, remap(rgb, PAL(uHairSrc, y), PAL(uHairDst, y), HAIR_DETAIL), reg.g);
  fragColor = vec4(o * c.a, c.a);
}
