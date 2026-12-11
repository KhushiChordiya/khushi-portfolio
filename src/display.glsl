#version 300 es

precision highp float;

out vec4 myOutputColor;
uniform vec3 iResolution;
uniform float iTime;
uniform sampler2D iChannel0; // Buffer A
uniform sampler2D iChannel1; // Noise/Dither texture
uniform float iHold;
uniform float iGlitch;
uniform vec3 iGlitchColor;
uniform float iGlitchColorAmt;

const float range = 3.0;
const float GLITCH_SPEED = 0.6;

#define MAX_SHOCKS 4
uniform vec4 iShocks[MAX_SHOCKS];
// Le rayon final est calculé par onde (coin d'écran le plus éloigné) : au-delà de 1, l'anneau sort de l'écran
// avant la fin de l'ease, encore bien visible, au lieu d'atteindre les bords pendant qu'il s'efface
const float SHOCK_OVERSHOOT = 0.72; //0.75 0.93
const float SHOCK_WIDTH = 0.07; // épaisseur de l'anneau
// Seconde moitié de l'ancien expo.inOut sur 2.8 s : 1.4 s, à un quart de la force (decay² y partait de 0.5² = 0.25)
const float SHOCK_LIFE  = 1.5;  // secondes
const float SHOCK_STRENGTH = 0.25; // force globale de la poussée et de la déformation
// Extinction : pleine force jusqu'à cette part de la vie, puis effacement doux jusqu'à la fin.
// Le ralentissement de l'ease se voit ainsi à l'écran au lieu d'arriver quand l'onde est déjà presque éteinte
const float SHOCK_FADE_START = 0.;
const float SHOCK_DARKEN = 1.;    // assombrissement du rendu sur l'anneau (0 = aucun, 1 = noir au pic)
uniform sampler2D iShockFibers;       // test-noise-6.jpg : le front avance plus vite le long des fibres claires
const float SHOCK_FIBER = 0.075;       // 0.05 avance du front dans les fibres, en part du rayon (0 = cercle parfait)
const float SHOCK_FIBER_SCALE = 1.50;  // répétitions de la texture sur la hauteur d'écran (plus grand = fibres plus fines)

// Progression du rayon (0 → 1 sur la durée de vie) : départ explosif puis freinage, comme un souffle
// qui perd son énergie. Équivalent de expo.out, soit la seconde moitié d'expo.inOut : un ease « in » au début
// laisserait le rayon proche de 0 et l'anneau, centré sur l'impact, y ferait une tache. Alternatives :
//   power3.out : 1.0 - pow(1.0 - t, 3.0)
//   power2.out : 1.0 - (1.0 - t) * (1.0 - t)
//   linéaire   : t
float shockEase(float t) {
    return 1.0 - pow(1.0 - t, 3.0);
}

vec2 shockField(vec2 fragPx) {
    vec2 f = vec2(0.0);
    vec2 fiberUv = fragPx / iResolution.y * SHOCK_FIBER_SCALE;
    for (int i = 0; i < MAX_SHOCKS; i++) {
        vec4 s = iShocks[i];
        float age = iTime - s.z;
        // Conditions sur des uniforms : identiques pour tous les pixels, pas de divergence
        if (s.w <= 0.0 || age < 0.0 || age > SHOCK_LIFE) continue;
        vec2 d = (fragPx - s.xy) / iResolution.y;
        float dist = length(d);
        // Rainures : la distance parcourue est raccourcie dans les fibres claires et allongée dans les sillons sombres,
        // le front y arrive plus tôt et dessine les fibres en s'étendant. Proportionnel à dist : l'onde part ronde
        // de l'impact et se ramifie en grandissant. Décalage par onde (instant de départ) : chacune suit d'autres fibres
        float fiber = texture(iShockFibers, fiberUv + fract(s.z * vec2(0.1234, 0.0789))).r;
        float reach = dist * (1.0 - SHOCK_FIBER * (fiber * 2.0 - 1.0));
        // Traverse tout l'écran quel que soit l'impact : rayon final jusqu'au coin le plus éloigné, avec les marges
        // des sillons sombres (reach jusqu'à dist × (1 + SHOCK_FIBER)) et de l'épaisseur de l'anneau
        vec2 farCorner = max(s.xy, iResolution.xy - s.xy) / iResolution.y;
        float maxRadius = (length(farCorner) * (1.0 + SHOCK_FIBER) + SHOCK_WIDTH * 2.0) * SHOCK_OVERSHOOT;
        float radius = maxRadius * shockEase(age / SHOCK_LIFE);
        float x = (reach - radius) / SHOCK_WIDTH;
        float ring = exp(-x * x);
        // Tant que le rayon est plus petit que l'anneau, la cloche couvre l'impact et ferait une tache pleine :
        // l'onde n'apparaît qu'une fois l'anneau détaché du centre (quelques centièmes de seconde avec expo.out)
        ring *= smoothstep(0.0, SHOCK_WIDTH * 2.0, radius);
        float decay = 1.0 - smoothstep(SHOCK_FADE_START, 1.0, age / SHOCK_LIFE);
        f += d / max(dist, 1e-4) * ring * decay * s.w * SHOCK_STRENGTH;
    }
    return f;
}


//2D (returns 0 - 1)
float random2d(vec2 n) { 
    return fract(sin(dot(n, vec2(12.9898, 4.1414))) * 43758.5453);
}

float randomRange(in vec2 seed, in float mn, in float mx) {
    return mn + random2d(seed) * (mx - mn);
}

// return 1 if v inside 1d range
float insideRange(float v, float bottom, float top) {
    return step(bottom, v) - step(top, v);
}

vec3 shade(vec2 uv) {
    // 1. Pré-calcul des inverses pour remplacer les divisions par des multiplications
    vec2 invRes = 1.0 / iResolution.xy;

    // Valeur depuis le Buffer A
    float gray = texture(iChannel0, uv).r;

    // 2. Simplification mathématique radicale de "unit" (les facteurs s'annulent)
    vec2 unit2D = range * invRes;

    // Échantillonnage explicite des voisins (Clarté + Performance)
    float left   = texture(iChannel0, uv - vec2(unit2D.x, 0.0)).r;
    float right  = texture(iChannel0, uv + vec2(unit2D.x, 0.0)).r;
    float down   = texture(iChannel0, uv - vec2(0.0, unit2D.y)).r;
    float up     = texture(iChannel0, uv + vec2(0.0, unit2D.y)).r;

    // Calcul des normales (gray * gray * gray remplacé par un pow plus propre ou conservé pour la rapidité)
    vec3 normal = normalize(vec3(
        right - left,
        down - up,
        pow(gray, 3.0)
    ));

    // Backlight : dot(normal, vec3(0,0,1)) est strictement équivalent à normal.z
    vec3 color = vec3(0.3) * (1.0 - abs(normal.z));

    // Specular : Pré-calcul de la direction normalisée de la lumière (évite un normalize() par pixel)
    // normalize(vec3(0, 1, 2)) -> 1/sqrt(5) et 2/sqrt(5)
    const vec3 dir = vec3(0.0, 0.4472136, 0.8944272);
    
    // On calcule le produit scalaire UNE seule fois pour le specular ET le rainbow
    float ndotl = dot(normal, dir);

    float specular = pow(ndotl * 0.5 + 0.5, 20.0);
    color += vec3(0.5) * smoothstep(0.2, 1.0, specular);

    // Rainbow
    float rainbowThreshold = mix(0.15, 1.0, iHold);
    float rainbowPhase = ndotl * 4.0 - uv.y * 3.0 - 3.0 + iTime * 2.;    
    vec3 tint = 0.5 + 0.5 * cos(vec3(1.0, 2.0, 3.0) + rainbowPhase);
    color += tint * smoothstep(rainbowThreshold, 0.0, gray);

    // Dither (Optimisation de la division par la taille de la texture)
    vec2 invDitherSize = 1.0 / vec2(textureSize(iChannel1, 0));
    vec2 ditherUV = gl_FragCoord.xy * invDitherSize;
    float dither = texture(iChannel1, ditherUV).r;
    color -= dither * 0.1;

    // Background & Final Mix
    vec3 background = vec3(0.0);
    color = mix(background, clamp(color, 0.0, 1.0), smoothstep(0.01, 0.1, gray));

    
    return color;
}

void main() {
    vec2 invRes = 1.0 / iResolution.xy;
    // Onde de choc : l'anneau réfracte le rendu, comme une lentille qui s'élargit
    vec2 shock = shockField(gl_FragCoord.xy);
    vec2 uv = (gl_FragCoord.xy - shock * iResolution.y * 0.03) * invRes;

    vec3 outCol = shade(uv);

    float amt = iGlitch;
    if (amt > 0.001) {
        float time = floor(iTime * GLITCH_SPEED * 60.0);

        // tranches horizontales décalées
        float maxOffset = amt * 0.5;
        for (float i = 0.0; i < 10.0 * amt; i += 1.0) {
            float sliceY = random2d(vec2(time, 2345.0 + i));
            float sliceH = random2d(vec2(time, 9035.0 + i)) * 0.25;
            float hOffset = randomRange(vec2(time, 9625.0 + i), -maxOffset, maxOffset);
            if (insideRange(uv.y, sliceY, fract(sliceY + sliceH)) == 1.0) {
                outCol = shade(vec2(uv.x + hOffset, uv.y));
            }
        }

        // léger décalage chromatique sur un seul canal
        float maxColOffset = amt / 6.0;
        vec2 colOffset = vec2(
            randomRange(vec2(time, 9545.0), -maxColOffset, maxColOffset),
            randomRange(vec2(time, 7205.0), -maxColOffset, maxColOffset)
        );
        vec3 rCol = shade(uv + colOffset);
        vec3 bCol = shade(uv - colOffset);
        outCol.r = rCol.r;
        outCol.b = bCol.b;
        outCol = mix(outCol, iGlitchColor, amt * iGlitchColorAmt);
    }

    // Onde de choc plus sombre : intensité de l'anneau ramenée à 0 → 1 (sans SHOCK_STRENGTH ni la force de l'onde),
    // elle suit donc la forme et l'extinction de l'anneau
    float shockMask = clamp(length(shock) / SHOCK_STRENGTH, 0.0, 1.0);
    outCol *= 1.0 - shockMask * SHOCK_DARKEN;

    myOutputColor = vec4(outCol, 1.0);
}
