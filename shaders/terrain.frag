// Mélange des terrains d'une tuile de carte dessinée (lot V3-5).
//
// Entrées : 8 poids par pixel (somme = 1), répartis dans trois images
// RVB (uA : eau, terre, sable ; uB : herbe, forêt, désert ; uC : neige,
// roche). Chaque terrain a sa couleur et un grain de bruit qui lui est
// propre ; le contour des côtes, les hauts-fonds et le vieillissement du
// papier sont calculés ici.
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec4 uRect;     // Tuile dans le repère des fragments (x, y, l, h).
uniform vec2 uOrigine;  // Coin de la tuile, pixels de la carte.
uniform vec2 uTaille;   // Taille de la tuile, pixels de la carte.
uniform vec2 uCarte;    // Taille de la carte.
uniform vec3 uEau;
uniform vec3 uTerre;
uniform vec3 uSable;
uniform vec3 uHerbe;
uniform vec3 uForet;
uniform vec3 uDesert;
uniform vec3 uNeige;
uniform vec3 uRoche;
uniform vec3 uPapier;
uniform vec3 uEncre;
uniform float uContour;  // 0 ou 1.
uniform float uVieux;    // 0 à 1.
uniform float uTexel;    // 1 / côté de la tuile de masque.

uniform sampler2D uA;
uniform sampler2D uB;
uniform sampler2D uC;

out vec4 fragColor;

float hash(vec2 p) {
  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float bruit(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
             u.y);
}

float terre(vec2 uv) {
  return 1.0 - texture(uA, clamp(uv, vec2(0.0), vec2(1.0))).r;
}

void main() {
  vec2 uv = (FlutterFragCoord().xy - uRect.xy) / uRect.zw;
  vec2 pos = uOrigine + uv * uTaille;
  vec3 a = texture(uA, uv).rgb;
  vec3 b = texture(uB, uv).rgb;
  vec2 c = texture(uC, uv).rg;

  float n1 = bruit(pos / 6.0);
  float n2 = bruit(pos / 18.0);
  float n3 = bruit(pos / 45.0);

  // Hauts-fonds : l'eau s'éclaircit près des côtes.
  float proche = 0.0;
  for (int k = 0; k < 4; k++) {
    float d = uTexel * (2.0 + float(k) * 2.5);
    proche += terre(uv + vec2(d, 0.0)) + terre(uv - vec2(d, 0.0)) +
              terre(uv + vec2(0.0, d)) + terre(uv - vec2(0.0, d));
  }
  proche = clamp(proche / 8.0, 0.0, 1.0);
  vec3 eau = mix(uEau * (0.94 + 0.06 * n3), mix(uEau, vec3(1.0), 0.3),
                 proche * 0.6);

  vec3 col = a.r * eau
           + a.g * uTerre * (0.9 + 0.12 * n2)
           + a.b * uSable * (0.94 + 0.08 * n1)
           + b.r * uHerbe * (0.9 + 0.12 * n2)
           + b.g * uForet * (0.78 + 0.3 * bruit(pos / 11.0))
           + b.b * uDesert * (0.93 + 0.1 * n1)
           + c.r * uNeige * (0.97 + 0.04 * n2)
           + c.g * uRoche * (0.82 + 0.22 * bruit(pos / 9.0));

  // Contour des côtes : là où la terre change vite.
  float e = uTexel * 1.2;
  float g = abs(terre(uv + vec2(e, 0.0)) - terre(uv - vec2(e, 0.0))) +
            abs(terre(uv + vec2(0.0, e)) - terre(uv - vec2(0.0, e)));
  float trait = smoothstep(0.35, 0.8, g) * uContour;
  col = mix(col, uEncre, trait * 0.85);

  // Vieillissement : teinte du papier, taches, bords assombris.
  vec2 m = pos / uCarte - 0.5;
  float vignette = smoothstep(0.3, 0.75, length(m * vec2(1.0, 1.3)));
  col = mix(col, col * uPapier * 1.08, uVieux * 0.6);
  col *= 1.0 - uVieux * (0.12 * bruit(pos / 140.0) + 0.35 * vignette);

  fragColor = vec4(col, 1.0);
}
