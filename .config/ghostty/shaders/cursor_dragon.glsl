// --- Dragon Cursor Trail (green Chinese dragon) ---
// Keeps your existing uniforms & rectangle cursor, replaces trail math.

float ease(float x) { return pow(1.0 - x, 10.0); }

float sdBox(in vec2 p, in vec2 xy, in vec2 b) {
    vec2 d = abs(p - xy) - b;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}
float getSdfRectangle(in vec2 p, in vec2 xy, in vec2 b) {
    vec2 d = abs(p - xy) - b;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// Signed distance of a triangle edge (helper for horns, optional)
float sdSegment(vec2 p, vec2 a, vec2 b) {
    vec2 pa = p - a, ba = b - a;
    float h = clamp(dot(pa,ba)/dot(ba,ba), 0.0, 1.0);
    return length(pa - ba*h);
}

vec2 normalize(vec2 value, float isPosition) {
    return (value * 2.0 - (iResolution.xy * isPosition)) / iResolution.y;
}

float blend(float t) {
    float sqr = t * t;
    return sqr / (2.0 * (sqr - t) + 1.0);
}

float antialising(float distance) {
    return 1. - smoothstep(0., normalize(vec2(2., 2.), 0.).x, distance);
}

float determineStartVertexFactor(vec2 a, vec2 b) {
    float condition1 = step(b.x, a.x) * step(a.y, b.y);
    float condition2 = step(a.x, b.x) * step(b.y, a.y);
    return 1.0 - max(condition1, condition2);
}

vec2 getRectangleCenter(vec4 rectangle) {
    return vec2(rectangle.x + (rectangle.z / 2.), rectangle.y - (rectangle.w / 2.));
}

// --- Dragon palette ---
vec3 dragonGreen(float t) {
    // gradient jade -> emerald
    vec3 a = vec3(0.05, 0.45, 0.15);
    vec3 b = vec3(0.08, 0.85, 0.32);
    return mix(a, b, t);
}
const vec3 GOLD = vec3(0.95, 0.82, 0.28);
const vec3 SHADOW = vec3(0.02, 0.12, 0.04);

// Your original colors kept for the cursor box fill (unused for trail)
const vec4 TRAIL_COLOR = vec4(1.0, 0.725, 0.161, 1.0);
const vec4 CURRENT_CURSOR_COLOR = TRAIL_COLOR;
const vec4 PREVIOUS_CURSOR_COLOR = TRAIL_COLOR;
const vec4 TRAIL_COLOR_ACCENT = vec4(1.0, 0., 0., 1.0);

const float DURATION = .5;
const float OPACITY = .2;

// Cheap AA based on screen-space derivatives
float aaWidth() {
    return 1.5 / iResolution.y;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord)
{
    #if !defined(WEB)
    fragColor = texture(iChannel0, fragCoord.xy / iResolution.xy);
    #endif

    // Normalized coordinates (-1..1 on shorter axis)
    vec2 uv = normalize(fragCoord, 1.);

    // Cursor state normalized
    vec4 cur = vec4(normalize(iCurrentCursor.xy, 1.), normalize(iCurrentCursor.zw, 0.));
    vec4 prv = vec4(normalize(iPreviousCursor.xy, 1.), normalize(iPreviousCursor.zw, 0.));

    // Centers (using your helper)
    vec2 cC = getRectangleCenter(cur);
    vec2 cP = getRectangleCenter(prv);

    // Progress (for fade)
    float progress = blend(clamp((iTime - iTimeCursorChange) / DURATION, 0.0, 1.0));
    float easedProgress = ease(progress);

    // Segment frame: along (u) and across (v)
    vec2 seg = cC - cP;
    float segLen = max(length(seg), 1e-5);
    vec2 dir = seg / segLen;
    vec2 nrm = vec2(-dir.y, dir.x);

    vec2 dP = uv - cP;
    float u = clamp(dot(dP, dir), 0.0, segLen);
    float v = dot(dP - dir*u, nrm);

    // Serpentine taper + subtle wobble
    float baseR = max(cur.w, 0.02) * 0.38;
    float tipR  = baseR * 0.45;
    float t = (segLen > 0.0) ? (u / segLen) : 0.0;
    float wobble = 0.12 * sin(14.0 * t * 3.14159 + iTime * 6.0);
    float radius = mix(baseR, tipR, t) * (1.0 + wobble);

    // Body SDF (tube along the segment)
    float sdfBody = abs(v) - radius;

    // Scales pattern (diamond-like interference using two combs)
    float comb1 = abs(fract(u * 22.0) - 0.5);
    float comb2 = abs(fract((u + v*0.35) * 22.0) - 0.5);
    float scales = smoothstep(0.15, 0.45, 0.5 - 0.6 * min(comb1, comb2));

    // Edge gold highlight
    float aw = aaWidth();
    float edge = 1.0 - smoothstep(0.0, aw*1.5, abs(sdfBody));
    float innerRim = 1.0 - smoothstep(0.006, 0.006 + aw*2.0, radius - abs(v));

    // Fade along length (tail fades out)
    float trailFade = 1.0 - smoothstep(0.85, 1.0, t);
    float timeFade = clamp(1.0 - (distance(cC, uv) / (segLen * max(easedProgress, 1e-3))), 0.0, 1.0);

    // Base dragon color (green gradient with slight dark underside by v)
    float shade = 0.55 + 0.45 * t;                  // brighter toward the head
    float underside = 0.85 + 0.15 * smoothstep(0.0, radius, v); // darker on belly
    vec3 baseCol = dragonGreen(shade) * underside;

    // Mix in scale glints
    vec3 scaleCol = mix(baseCol, baseCol * 1.25, scales);

    // Gold edge (outer line)
    vec3 goldLine = GOLD * pow(edge, 1.5);

    // Slight gold spine (inner rim)
    vec3 spine = GOLD * 0.45 * pow(innerRim, 1.2);

    // Compose dragon body color
    vec3 dragonCol = scaleCol + goldLine + spine;

    // Optional “head” near the current cursor: a brighter disc + tiny red eye
    float headR = mix(baseR*0.9, baseR*0.6, 0.4);
    float headSdf = length(uv - cC) - headR;
    float headMask = 1.0 - smoothstep(0.0, aw*2.0, headSdf);
    vec3 headCol = mix(dragonCol * 1.15, dragonCol * 1.35, headMask);

    // Small eye (red dot toward the leading side)
    vec2 eyePos = cC + nrm * (headR*0.35) + dir * (headR*0.20);
    float eye = 1.0 - smoothstep(0.0, aw*1.2, length(uv - eyePos) - headR*0.15);
    headCol = mix(headCol, vec3(0.8, 0.08, 0.06), eye);

    // Body/head mask and opacity
    float bodyMask = 1.0 - smoothstep(0.0, aw*2.0, sdfBody);
    float dragonAlpha = clamp(trailFade * timeFade, 0.0, 1.0);

    vec4 bg = fragColor;

    // Paint dragon
    vec3 dragonPaint = mix(dragonCol, headCol, headMask);
    vec3 withDragon = mix(bg.rgb, dragonPaint, bodyMask * dragonAlpha);

    // Keep your cursor rectangle on top
    vec2 offsetFactor = vec2(-.5, 0.5);
    float sdfCursor = getSdfRectangle(uv, cur.xy - (cur.zw * offsetFactor), cur.zw * 0.5);
    vec3 cursorCol = mix(withDragon, vec3(0.1, 0.1, 0.1), 1.0 - smoothstep(0.0, aw*2.0, sdfCursor));

    fragColor = vec4(cursorCol, 1.0);
}
