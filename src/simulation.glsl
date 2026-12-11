#version 300 es

precision highp float;

out vec4 myOutputColor;
uniform vec3 iResolution;
uniform float iTime;
uniform sampler2D iChannel0; // Noise texture
uniform sampler2D iChannel1; // Feedback buffer
uniform vec4 iMouse;
uniform vec2 iMousePrev;
uniform float iTimeDelta;
uniform float iPixelScale;
uniform vec4 iTargetRect;   
uniform float iTargetActive;
uniform float iScroll;
uniform float iMouseStopped;
uniform float iTargetLeaving;
uniform float iIntro;
uniform float iIntroTurbulence;
uniform float iIntroDistort;
uniform float iIntroScale;
uniform float iIntroThreshold;
uniform float iIntroSpeed;
uniform float iIntroBlobsRadius;

const float speed = .01;
const float scale = .075; 
const float fade = .95; 
const float strength = 1.85; 
const float baseRange = 6.0;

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


vec3 fbm(vec3 p) {
    vec3 result = vec3(0.0);
    float amplitude = 0.5;
    float invAmplitude = 2.0;
    float z = p.z * 0.2;
    float fractZ = fract(z);
    
    vec2 p_uv1 = p.xy + vec2(z, 0.0);
    vec2 p_uv2 = p.xy + vec2(0.0, z);
    
    for (float i = 0.0; i < 3.0; i++) { 
        vec3 n1 = texture(iChannel0, p_uv1 * invAmplitude).rgb;
        vec3 n2 = texture(iChannel0, p_uv2 * invAmplitude).rgb;
        result += mix(n1, n2, fractZ) * amplitude;
        
        amplitude *= 0.33333333;
        invAmplitude *= 3.0;
    }
    return result;
}

void main() {
    float invResY = 1.0 / iResolution.y;
    vec2 invAspect = vec2(iResolution.y / iResolution.x, 1.0);

    vec2 uv = gl_FragCoord.xy / iResolution.xy;
    vec2 uvCentered = (gl_FragCoord.xy - 0.5 * iResolution.xy) * invResY;

    vec2 mouse = (iMouse.xy - 0.5 * iResolution.xy) * invResY;
    
    float useMouse = step(0.5, iMouse.z) * (1.0 - iIntro);
    vec2 pos = mix(mouse, vec2(0.0), iIntro);

    float brushActive = max(useMouse, iIntro);

    vec2 dirMouse = uvCentered - mouse;
    float distMouse = length(dirMouse);
    float mouseForce = smoothstep(0.2, 0.0, distMouse) * useMouse;
    
    vec2 mousePrev = (iMousePrev - 0.5 * iResolution.xy) * invResY;
    vec2 posPrev = mix(mousePrev, vec2(0.0), iIntro);

    // Distance au segment [posPrev, pos] : évite les taches détachées quand le pointeur va vite
    vec2 segA = posPrev * brushActive;
    vec2 segAB = pos * brushActive - segA;
    float segH = clamp(dot(uvCentered - segA, segAB) / max(dot(segAB, segAB), 1e-6), 0.0, 1.0);
    vec2 p = uvCentered - (segA + segAB * segH);
    
    vec2 unit2D = (baseRange / 472.0) * invAspect;
    
    float center = texture(iChannel1, uv).r;
    float left   = texture(iChannel1, uv - vec2(unit2D.x, 0.0)).r;
    float right  = texture(iChannel1, uv + vec2(unit2D.x, 0.0)).r;
    float down   = texture(iChannel1, uv - vec2(0.0, unit2D.y)).r;
    float up     = texture(iChannel1, uv + vec2(0.0, unit2D.y)).r;

    float z = center * center + 0.001;
    vec2 normalXY = vec2(left - right, down - up);
    float len = sqrt(dot(normalXY, normalXY) + z * z);
    vec2 normal_xy = normalXY / len;
    vec2 distortion = -normal_xy + (dirMouse * mouseForce * 30.0) * iTargetActive;

    float turbulenceBoost = mix(1.0, iIntroTurbulence, iIntro);
    vec3 spice = fbm(vec3(uvCentered * scale * turbulenceBoost, iTime * speed * turbulenceBoost));
    float angle = spice.x * 12.566;
    vec2 offsetSpice = vec2(cos(angle), sin(angle));
    
    float distScale = (strength - iTargetActive * 0.75 + iTargetLeaving * 0.25 + iIntro * iIntroDistort) * invResY;
    // Survol d'une target : débordement en pixels CSS pour qu'il ait la même taille quel que soit le DPR.
    // La traînée de la souris garde son rendu en pixels physiques
    distScale *= mix(1.0, iPixelScale, iTargetActive);
    uv += (distortion + offsetSpice) * invAspect * distScale;

    // Onde de choc : on lit plus près du centre, le liquide est chassé vers l'extérieur (~25 px par frame au pic)
    vec2 shock = shockField(gl_FragCoord.xy);
    uv -= shock * invAspect * 25.0 * invResY;

    vec4 frame = texture(iChannel1, uv);
    
    float radius = mix(0.08, 0.12, 1.0 - frame.r);
    float noisyRadius = (1.0 - iTargetActive) * (radius + (spice.y - 0.5) * 0.05);
    float paint = 1.0 - smoothstep(noisyRadius * 0.2, noisyRadius, length(p));
    paint *= (0.5 + spice.z * 0.5) * brushActive;

    // Champ de taches multiples pour l'intro (décorrélé du bruit de distorsion via offset temporel)
    // Une fois l'intro finie (iIntro = 0), l'enveloppe est nulle : on saute le calcul plutôt que de le multiplier par 0.
    // Condition sur un uniform (identique pour tous les pixels) : pas de divergence, mipmaps du bruit non affectées
    float introBlobs = 0.0;
    if (iIntro > 0.0) {
        vec3 introNoise = fbm(vec3(uvCentered * iIntroScale, iTime * iIntroSpeed + 50.0));
        introBlobs = smoothstep(iIntroThreshold - 0.15, iIntroThreshold + 0.15, introNoise.x);

        // Enveloppe radiale : rétrécit vers le centre quand iIntro diminue
        float distFromCenter = length(uvCentered);
        float envelopeRadius = iIntro * iIntroBlobsRadius;
        // Inégalité stricte : avec step(), quand iIntro = 0 le pixel pile au centre (dimensions impaires) restait à 1
        // et peignait en continu une petite tache au centre
        float radialEnvelope = float(distFromCenter < envelopeRadius); // 1.0 si dedans, 0.0 si dehors
        introBlobs *= radialEnvelope;
    }

    float finalValue = 0.0;
    bool isMasked = false;

    if (iTargetActive > 0.5) {
        float phaseShift = spice.x * 200.0; 
        float localPulse = sin(iTime * 3.0 + phaseShift) * 0.012;
        vec2 wobble = spice.xy * 0.05;
        vec2 targetSize = (iTargetRect.zw * 0.5) * invResY + localPulse;
        vec2 targetCenter = ((iTargetRect.xy + iTargetRect.zw * 0.5) - 0.5 * iResolution.xy) * invResY;
        vec2 pBox = uvCentered - targetCenter + wobble;
        
        if (all(lessThan(abs(pBox), targetSize))) {
            isMasked = true;

            float startX = (useMouse > 0.5)
                ? clamp(mouse.x, targetCenter.x - targetSize.x, targetCenter.x + targetSize.x)
                : targetCenter.x;

            float fragX = uvCentered.x;
            float side = sign(fragX - startX);

            float neighborFragX = fragX - unit2D.x * side;

            vec2 neighborPBox = vec2(neighborFragX - targetCenter.x, pBox.y);

            float neighborOffset = 0.001 + (0.003 * iMouseStopped);
            float neighbor = texture(iChannel1, uv + vec2(neighborOffset, 0.0)).r + 
                              texture(iChannel1, uv - vec2(neighborOffset, 0.0)).r +
                              texture(iChannel1, uv + vec2(0.0, neighborOffset)).r +
                              texture(iChannel1, uv - vec2(0.0, neighborOffset)).r;

            float distFromStart = abs(fragX - startX);
            float reachThreshold = mix(0.6, 0.1, smoothstep(0.0, targetSize.x, distFromStart * (1.0 - neighbor)));

            float neighborInBox = smoothstep(reachThreshold, reachThreshold - 0.1, 1.0 - neighbor)
                                * float(all(lessThan(abs(neighborPBox), targetSize)));

            float propagation = smoothstep(0.0, 0.9, neighbor * neighborInBox);

            float mouseInput = smoothstep(0.08, 0.0, abs(fragX - startX)) * useMouse;

            float growthFactor = max(mouseInput, propagation);

            float boxWidth = targetSize.x * 2.0;
            float horizDist = abs(fragX - startX) / boxWidth;
            float resistance = smoothstep(0.0, 1.0, horizDist);

            float colonizationSpeed = (20.12 + spice.z * 0.1) * (1.0 - resistance * 0.6);

            float growth = mix(frame.r, 1.0, growthFactor * colonizationSpeed);
            finalValue = growth - 0.002 - (iScroll * 0.1);
        }
    }

    if (!isMasked) {
        float dynamicFade = fade + iScroll * 0.2 + iTargetLeaving * 1.;
        finalValue = max(max(paint, introBlobs), frame.r - iTimeDelta * dynamicFade);
        // Crête de liquide sur le front de l'onde
        finalValue = max(finalValue, length(shock) * 0.5);
    }

    myOutputColor = vec4(clamp(finalValue, 0.0, 1.0));
}
