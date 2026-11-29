// ============================================================================
// CELESTIAL CLOUD CITY + CLOUD PALACE DRAGON — Procedural Endless Masterpiece
// ============================================================================
// Pure GLSL ES 3.00 / Shadertoy procedural raymarched architecture + articulated
// Cloud Palace Dragon flight/bank/landing/perch/takeoff rig + true 3D volumetric
// upper cumulus & cloud sea + crepuscular god rays + micro-bump PBR.
// ============================================================================

// --- Art & Quality Controls -------------------------------------------------
#define DEBUG_MODE    0   // 0 final | 1 distance | 2 normals | 3 matId | 4 steps | 5 AO/clouds | 6 lighting
#define QUALITY       2   // 1 fast (mobile) | 2 hero (default) | 3 ultra (4x R2 AA)
#define DRAGON_CAM    0   // 0 main city | 1 perch side | 2 front+side | 3 3/4 flight | 4 bridge fixed | 5 studio track | 6 studio ground
#define DRAGON_STUDIO 0   // 0 full Celestial Cloud City | 1 fast dragon-only 480p studio preview (dragon + marble floor)
#define FORCE_LANDING 0   // 0 alternate landing/fly-through per 20s cycle | 1 force landing every cycle

// Library code below is bundled from shader-skills (MIT): https://github.com/gokayfem/shader-skills
// ---- shader-skills library: common ----
const float PI  = 3.14159265358979;
const float TAU = 6.28318530717959;
// Clamp to [0,1].
float saturate(float x) { return clamp(x, 0.0, 1.0); }
vec3 saturate(vec3 x) { return clamp(x, 0.0, 1.0); }
// Squared length.
float dot2(vec2 v) { return dot(v, v); }
float dot2(vec3 v) { return dot(v, v); }
// 2D rotation matrix. `rot2(a) * v` rotates v counter-clockwise by a radians. (cos, sin) is renormalized because GLSL ES leaves trig precision undefined: on SwiftShader and some mobile GPUs a raw cos/sin pair is far enough from unit length that rotations stop preserving distances.
mat2 rot2(float a) {
    vec2 cs = normalize(vec2(cos(a), sin(a)));
    return mat2(cs.x, cs.y, -cs.y, cs.x);
}

// ---- shader-skills library: hash ----
// PCG-style 1D integer hash.
uint pcgHash(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}
// 3D integer hash, three decorrelated outputs.
uvec3 pcg3d(uvec3 v) {
    v = v * 1664525u + 1013904223u;
    v.x += v.y * v.z;
    v.y += v.z * v.x;
    v.z += v.x * v.y;
    v ^= v >> 16u;
    v.x += v.y * v.z;
    v.y += v.z * v.x;
    v.z += v.x * v.y;
    return v;
}
// 4D integer hash, four decorrelated outputs (0 BigCrush failures in the JCGT study).
uvec4 pcg4d(uvec4 v) {
    v = v * 1664525u + 1013904223u;
    v.x += v.y * v.w;
    v.y += v.z * v.x;
    v.z += v.x * v.y;
    v.w += v.y * v.z;
    v ^= v >> 16u;
    v.x += v.y * v.w;
    v.y += v.z * v.x;
    v.z += v.x * v.y;
    v.w += v.y * v.z;
    return v;
}
// Map a uint to [0,1) using the top 24 bits, so the result can never round up to 1.0.
float uintToUnit(uint h) { return float(h >> 8u) * (1.0 / 16777216.0); }
vec2 uintToUnit(uvec2 h) { return vec2(h >> 8u) * (1.0 / 16777216.0); }
vec3 uintToUnit(uvec3 h) { return vec3(h >> 8u) * (1.0 / 16777216.0); }
vec4 uintToUnit(uvec4 h) { return vec4(h >> 8u) * (1.0 / 16777216.0); }
// Random float in [0,1) for an integer-valued input.
float hash11(float p) { return uintToUnit(pcgHash(uint(int(floor(p))))); }
// Random float in [0,1) for an integer-valued 2D input.
float hash12(vec2 p) {
    uvec2 q = uvec2(ivec2(floor(p)));
    return uintToUnit(pcgHash(q.x + pcgHash(q.y)));
}
// Random float in [0,1) for an integer-valued 3D input.
float hash13(vec3 p) {
    uvec3 q = uvec3(ivec3(floor(p)));
    return uintToUnit(pcgHash(q.x + pcgHash(q.y + pcgHash(q.z))));
}
// Random vec2 in [0,1)^2 for an integer-valued 2D input.
vec2 hash22(vec2 p) {
    ivec2 q = ivec2(floor(p));
    return uintToUnit(pcg3d(uvec3(q.x, q.y, 0x2545u))).xy;
}
// Random vec3 in [0,1)^3 for an integer-valued 3D input.
vec3 hash33(vec3 p) { return uintToUnit(pcg3d(uvec3(ivec3(floor(p))))); }
// Random vec4 in [0,1)^4 for an integer-valued 4D input.
vec4 hash44(vec4 p) { return uintToUnit(pcg4d(uvec4(ivec4(floor(p))))); }

// ---- shader-skills library: noise ----
// Quintic fade 6t^5 - 15t^4 + 10t^3: C2-continuous interpolation weights for lattice noise.
vec2 quinticFade(vec2 f) { return f * f * f * (f * (f * 6.0 - 15.0) + 10.0); }
vec3 quinticFade(vec3 f) { return f * f * f * (f * (f * 6.0 - 15.0) + 10.0); }
// Derivative of quinticFade: 30 t^2 (t - 1)^2.
vec2 quinticFadeDeriv(vec2 f) { return 30.0 * f * f * (f * (f - 2.0) + 1.0); }
vec3 quinticFadeDeriv(vec3 f) { return 30.0 * f * f * (f * (f - 2.0) + 1.0); }
// Unit gradient for a 2D lattice point.
vec2 latticeGradient(vec2 cell) {
    float a = TAU * hash12(cell);
    return vec2(cos(a), sin(a));
}
// 2D gradient (Perlin-style) noise with analytic derivatives. Returns vec3(value, d/dx, d/dy). Gradient noise has less grid-aligned blockiness than value noise. Prefer it for fBm.
vec3 gradientNoiseD(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = quinticFade(f), du = quinticFadeDeriv(f);
    vec2 ga = latticeGradient(i);
    vec2 gb = latticeGradient(i + vec2(1.0, 0.0));
    vec2 gc = latticeGradient(i + vec2(0.0, 1.0));
    vec2 gd = latticeGradient(i + vec2(1.0, 1.0));
    float va = dot(ga, f);
    float vb = dot(gb, f - vec2(1.0, 0.0));
    float vc = dot(gc, f - vec2(0.0, 1.0));
    float vd = dot(gd, f - vec2(1.0, 1.0));
    float k = va - vb - vc + vd;
    float value = va + u.x * (vb - va) + u.y * (vc - va) + u.x * u.y * k;
    vec2 deriv = ga + u.x * (gb - ga) + u.y * (gc - ga) + u.x * u.y * (ga - gb - gc + gd)
               + du * (vec2(vb - va, vc - va) + u.yx * k);
    return vec3(value, deriv);
}
// 2D gradient noise.
float gradientNoise(vec2 p) { return gradientNoiseD(p).x; }
// Dot product of a hashed 3D gradient with the offset to its lattice corner.
float latticeGradDot(vec3 cell, vec3 corner, vec3 f) {
    vec3 g = hash33(cell + corner) * 2.0 - 1.0;
    return dot(g, f - corner);
}
// 3D gradient noise.
float gradientNoise(vec3 p) {
    vec3 i = floor(p), f = fract(p);
    vec3 u = quinticFade(f);
    return mix(mix(mix(latticeGradDot(i, vec3(0, 0, 0), f), latticeGradDot(i, vec3(1, 0, 0), f), u.x),
                   mix(latticeGradDot(i, vec3(0, 1, 0), f), latticeGradDot(i, vec3(1, 1, 0), f), u.x), u.y),
               mix(mix(latticeGradDot(i, vec3(0, 0, 1), f), latticeGradDot(i, vec3(1, 0, 1), f), u.x),
                   mix(latticeGradDot(i, vec3(0, 1, 1), f), latticeGradDot(i, vec3(1, 1, 1), f), u.x), u.y), u.z);
}
// 3D gradient noise with analytic derivatives. Returns vec4(value, d/dx, d/dy, d/dz); value equals gradientNoise(p). The trilinear blend is expanded as a polynomial in the fade weights, so the gradient is the same blend of the corner gradients plus the chain-rule term of the fade.
vec4 gradientNoiseD(vec3 p) {
    vec3 i = floor(p), f = fract(p);
    vec3 u = quinticFade(f), du = quinticFadeDeriv(f);
    vec3 g000 = hash33(i) * 2.0 - 1.0;
    vec3 g100 = hash33(i + vec3(1, 0, 0)) * 2.0 - 1.0;
    vec3 g010 = hash33(i + vec3(0, 1, 0)) * 2.0 - 1.0;
    vec3 g110 = hash33(i + vec3(1, 1, 0)) * 2.0 - 1.0;
    vec3 g001 = hash33(i + vec3(0, 0, 1)) * 2.0 - 1.0;
    vec3 g101 = hash33(i + vec3(1, 0, 1)) * 2.0 - 1.0;
    vec3 g011 = hash33(i + vec3(0, 1, 1)) * 2.0 - 1.0;
    vec3 g111 = hash33(i + vec3(1, 1, 1)) * 2.0 - 1.0;
    float v000 = dot(g000, f);
    float v100 = dot(g100, f - vec3(1, 0, 0));
    float v010 = dot(g010, f - vec3(0, 1, 0));
    float v110 = dot(g110, f - vec3(1, 1, 0));
    float v001 = dot(g001, f - vec3(0, 0, 1));
    float v101 = dot(g101, f - vec3(1, 0, 1));
    float v011 = dot(g011, f - vec3(0, 1, 1));
    float v111 = dot(g111, f - vec3(1, 1, 1));
    // value = v000 + kx u.x + ky u.y + kz u.z + kxy u.x u.y + kyz u.y u.z + kzx u.z u.x + kxyz u.x u.y u.z
    float kx = v100 - v000, ky = v010 - v000, kz = v001 - v000;
    float kxy = v000 - v100 - v010 + v110;
    float kyz = v000 - v010 - v001 + v011;
    float kzx = v000 - v100 - v001 + v101;
    float kxyz = -v000 + v100 + v010 - v110 + v001 - v101 - v011 + v111;
    float value = v000 + kx * u.x + ky * u.y + kz * u.z
                + kxy * u.x * u.y + kyz * u.y * u.z + kzx * u.z * u.x + kxyz * u.x * u.y * u.z;
    vec3 grad = g000 + (g100 - g000) * u.x + (g010 - g000) * u.y + (g001 - g000) * u.z
              + (g000 - g100 - g010 + g110) * u.x * u.y
              + (g000 - g010 - g001 + g011) * u.y * u.z
              + (g000 - g100 - g001 + g101) * u.z * u.x
              + (-g000 + g100 + g010 - g110 + g001 - g101 - g011 + g111) * u.x * u.y * u.z
              + du * vec3(kx + kxy * u.y + kzx * u.z + kxyz * u.y * u.z,
                          ky + kxy * u.x + kyz * u.z + kxyz * u.x * u.z,
                          kz + kyz * u.y + kzx * u.x + kxyz * u.x * u.y);
    return vec4(value, grad);
}
const int FBM_MAX_OCTAVES = 12;
// Fractional Brownian motion over 2D gradient noise. Each octave is rotated to hide lattice alignment. persistence 0.5 is the classic look (H = 1). Lower is smoother, higher is rougher.
float fbm(vec2 p, int octaves, float lacunarity, float persistence) {
    const mat2 octaveRotation = mat2(0.8, 0.6, -0.6, 0.8);
    float sum = 0.0, amp = 1.0, norm = 0.0;
    for (int i = 0; i < FBM_MAX_OCTAVES; i++) {
        if (i >= octaves) break;
        sum += amp * gradientNoise(p);
        norm += amp;
        amp *= persistence;
        p = lacunarity * (octaveRotation * p) + vec2(17.13, -3.71);
    }
    return 1.4 * sum / norm;
}
// 2D fBm with the usual defaults (lacunarity 2.01 so octave peaks never re-align, persistence 0.5).
float fbm(vec2 p, int octaves) { return fbm(p, octaves, 2.01, 0.5); }
// fBm over 3D gradient noise.
float fbm(vec3 p, int octaves, float lacunarity, float persistence) {
    const mat3 octaveRotation = mat3(0.00, 0.80, 0.60,
                                     -0.80, 0.36, -0.48,
                                     -0.60, -0.48, 0.64);
    float sum = 0.0, amp = 1.0, norm = 0.0;
    for (int i = 0; i < FBM_MAX_OCTAVES; i++) {
        if (i >= octaves) break;
        sum += amp * gradientNoise(p);
        norm += amp;
        amp *= persistence;
        p = lacunarity * (octaveRotation * p) + vec3(17.13, -3.71, 5.29);
    }
    return sum / norm;
}
// Ridged multifractal: inverted |noise| creates sharp crests; each octave is weighted by the previous one, so detail gathers along ridges.
float ridgedFbm(vec2 p, int octaves) {
    const mat2 octaveRotation = mat2(0.8, 0.6, -0.6, 0.8);
    float sum = 0.0, amp = 0.5, weight = 1.0, norm = 0.0;
    for (int i = 0; i < FBM_MAX_OCTAVES; i++) {
        if (i >= octaves) break;
        float n = 1.0 - abs(gradientNoise(p) * 1.4);
        n *= n;
        sum += amp * n * weight;
        norm += amp;
        weight = clamp(n * 2.0, 0.0, 1.0);
        amp *= 0.5;
        p = 2.01 * (octaveRotation * p) + vec2(17.13, -3.71);
    }
    return sum / norm;
}
// Perlin's turbulence: fBm of |noise|. The absolute value folds every zero crossing into a sharp crease, at every scale.
float turbulence(vec2 p, int octaves) {
    const mat2 octaveRotation = mat2(0.8, 0.6, -0.6, 0.8);
    float sum = 0.0, amp = 1.0, norm = 0.0;
    for (int i = 0; i < FBM_MAX_OCTAVES; i++) {
        if (i >= octaves) break;
        sum += amp * abs(gradientNoise(p));
        norm += amp;
        amp *= 0.5;
        p = 2.01 * (octaveRotation * p) + vec2(17.13, -3.71);
    }
    return 1.4 * sum / norm;   // |2D gradient noise| <= sqrt(2)/2
}
float turbulence(vec3 p, int octaves) {
    const mat3 octaveRotation = mat3(0.00, 0.80, 0.60,
                                     -0.80, 0.36, -0.48,
                                     -0.60, -0.48, 0.64);
    float sum = 0.0, amp = 1.0, norm = 0.0;
    for (int i = 0; i < FBM_MAX_OCTAVES; i++) {
        if (i >= octaves) break;
        sum += amp * min(abs(gradientNoise(p)), 1.0);
        norm += amp;
        amp *= 0.5;
        p = 2.01 * (octaveRotation * p) + vec3(17.13, -3.71, 5.29);
    }
    return sum / norm;
}
// Two-level domain warp f(p + s*r), r = fbm(p + s*q), q = fbm(p). Writes the intermediate warp vectors so they can drive color. Cost is 5 fBm calls.
float warpedFbm(vec2 p, float strength, int octaves, out vec2 q, out vec2 r) {
    q = vec2(fbm(p, octaves), fbm(p + vec2(3.1, 7.4), octaves));
    r = vec2(fbm(p + strength * q + vec2(9.7, 2.6), octaves),
             fbm(p + strength * q + vec2(6.3, 1.9), octaves));
    return fbm(p + strength * r, octaves);
}
// Exact distance to Voronoi cell borders, found in two passes: nearest point, then nearest bisector. Returns vec3(borderDistance, vectorToNearestPoint). Unlike F2-F1, the border distance is a true distance, so lines have constant width.
vec3 voronoiBorder(vec2 p, float jitter) {
    vec2 ip = floor(p), fp = fract(p);
    vec2 mg = vec2(0.0), mr = vec2(0.0);
    float md = 8.0;
    for (int j = -1; j <= 1; j++)
    for (int i = -1; i <= 1; i++) {
        vec2 g = vec2(float(i), float(j));
        vec2 r = g + jitter * hash22(ip + g) - fp;
        float d = dot(r, r);
        if (d < md) { md = d; mr = r; mg = g; }
    }
    md = 8.0;
    for (int j = -2; j <= 2; j++)
    for (int i = -2; i <= 2; i++) {
        vec2 g = mg + vec2(float(i), float(j));
        vec2 r = g + jitter * hash22(ip + g) - fp;
        if (dot2(mr - r) > 1e-5) {
            md = min(md, dot(0.5 * (mr + r), normalize(r - mr)));
        }
    }
    return vec3(md, mr);
}
// Interleaved gradient noise: cheap per-pixel noise whose 3x3 neighborhoods are nearly stratified. Not a hash. pixel must be integer pixel coordinates (floor(fragCoord)). The frame overload animates it for accumulation and TAA.
float interleavedGradientNoise(vec2 pixel) {
    return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}
float interleavedGradientNoise(vec2 pixel, int frame) {
    return interleavedGradientNoise(pixel + 5.588238 * float(frame % 64));
}

// ---- shader-skills library: sdf3d ----
// Sphere of radius r.
float sdSphere(vec3 p, float r) { return length(p) - r; }
// Axis-aligned box with half-extents b.
float sdBox(vec3 p, vec3 b) {
    vec3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}
// Box with rounded edges. The outer size stays b; r is the edge radius (r <= min(b)).
float sdRoundBox(vec3 p, vec3 b, float r) {
    vec3 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}
// Torus in the XZ plane. t.x = major radius, t.y = tube radius.
float sdTorus(vec3 p, vec2 t) {
    vec2 q = vec2(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
}
// Partial torus (arc) in the XY plane, symmetric about +Y. sc = vec2(sin, cos) of the half-aperture angle, ra = major radius, rb = tube radius.
float sdCappedTorus(vec3 p, vec2 sc, float ra, float rb) {
    p.x = abs(p.x);
    float k = (sc.y * p.x > sc.x * p.y) ? dot(p.xy, sc) : length(p.xy);
    return sqrt(max(dot(p, p) + ra * ra - 2.0 * ra * k, 0.0)) - rb;
}
// Vertical capped cylinder from y = -h to y = +h, radius r.
float sdCylinder(vec3 p, float h, float r) {
    vec2 d = abs(vec2(length(p.xz), p.y)) - vec2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}
// Capped cone (frustum) from y = -h (radius r1) to y = +h (radius r2). Set r2 = 0 for a pointed cone. Exact everywhere, including the base cap. Points below the base are outside.
float sdCappedCone(vec3 p, float h, float r1, float r2) {
    vec2 q = vec2(length(p.xz), p.y);
    vec2 top = vec2(r2, h);
    vec2 side = vec2(r2 - r1, 2.0 * h);
    vec2 toCap = vec2(q.x - min(q.x, (q.y < 0.0) ? r1 : r2), abs(q.y) - h);
    vec2 toSide = q - top + side * clamp(dot(top - q, side) / dot2(side), 0.0, 1.0);
    float s = (toSide.x < 0.0 && toCap.y < 0.0) ? -1.0 : 1.0;
    return s * sqrt(min(dot2(toCap), dot2(toSide)));
}
// Round cone: sphere r1 at y = 0 smoothly hulled with sphere r2 at y = h.
float sdRoundCone(vec3 p, float r1, float r2, float h) {
    float b = (r1 - r2) / h;
    float a = sqrt(1.0 - b * b);
    vec2 q = vec2(length(p.xz), p.y);
    float k = dot(q, vec2(-b, a));
    if (k < 0.0) return length(q) - r1;
    if (k > a * h) return length(q - vec2(0.0, h)) - r2;
    return dot(q, vec2(a, b)) - r1;
}
// Ellipsoid with semi-axes r. A fast approximation: the zero set is exact and the field is a bound outside for aspect ratios up to about 2:1. Inside, and for more stretched ellipsoids, the gradient exceeds 1 (measured: 2.5 at 4:1). March with stepScale 0.7-0.8 there, or build long shapes from sdCapsule / sdRoundCone instead.
float sdEllipsoid(vec3 p, vec3 r) {
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    if (k1 < 1e-8) return -min(r.x, min(r.y, r.z));
    return k0 * (k0 - 1.0) / k1;
}
// Sphere of radius r cut by the plane y = h, keeping the cap ABOVE the plane. h = 0 gives a dome on the ground; negative h keeps more than half. Needs |h| < r.
float sdCutSphere(vec3 p, float r, float h) {
    float w = sqrt(max(r * r - h * h, 0.0));
    vec2 q = vec2(length(p.xz), p.y);
    float s = max((h - r) * q.x * q.x + w * w * (h + r - 2.0 * q.y), h * q.x - w * q.y);
    return (s < 0.0) ? length(q) - r : (q.x < w) ? h - q.y : length(q - vec2(w, h));
}
// Unsigned distance to a 3D quadratic Bezier curve A-B-C; subtract a radius for a tube. Solves the closest-point cubic analytically. Falls back to a segment when the curve is straight.
float sdQuadraticBezier(vec3 pos, vec3 A, vec3 B, vec3 C) {
    vec3 a = B - A;
    vec3 b = A - 2.0 * B + C;
    vec3 c = a * 2.0;
    vec3 d = A - pos;
    float bb = dot(b, b);
    if (bb < 1e-10) {
        vec3 pa = pos - A, ca = C - A;
        return length(pa - ca * clamp(dot(pa, ca) / dot(ca, ca), 0.0, 1.0));
    }
    float kk = 1.0 / bb;
    float kx = kk * dot(a, b);
    float ky = kk * (2.0 * dot(a, a) + dot(d, b)) / 3.0;
    float kz = kk * dot(d, a);
    float pp = ky - kx * kx;
    float q = kx * (2.0 * kx * kx - 3.0 * ky) + kz;
    float h = q * q + 4.0 * pp * pp * pp;
    float res;
    if (h >= 0.0) {
        h = sqrt(h);
        vec2 x = (vec2(h, -h) - q) / 2.0;
        vec2 uv = sign(x) * pow(abs(x), vec2(1.0 / 3.0));
        float t = clamp(uv.x + uv.y - kx, 0.0, 1.0);
        res = dot2(d + (c + b * t) * t);
    } else {
        float z = sqrt(-pp);
        float v = acos(clamp(q / (pp * z * 2.0), -1.0, 1.0)) / 3.0;
        float m = cos(v);
        float n = sin(v) * 1.7320508;
        vec2 t = clamp(vec2(m + m, -n - m) * z - kx, 0.0, 1.0);
        res = min(dot2(d + (c + b * t.x) * t.x), dot2(d + (c + b * t.y) * t.y));
    }
    return sqrt(res);
}

// ---- shader-skills library: sdf2d ----
// Circle of radius r.
float sdCircle(vec2 p, float r) { return length(p) - r; }
// Axis-aligned rectangle with half-extents b.
float sdBox(vec2 p, vec2 b) {
    vec2 d = abs(p) - b;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}
// Unsigned distance to segment a-b. Subtract a width to get a stroke.
float sdSegment(vec2 p, vec2 a, vec2 b) {
    vec2 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h);
}
// Circular arc symmetric about +Y. sc = vec2(sin, cos) of the half-aperture, ra = radius, rb = stroke half-width.
float sdArc(vec2 p, vec2 sc, float ra, float rb) {
    p.x = abs(p.x);
    return ((sc.y * p.x > sc.x * p.y) ? length(p - sc * ra) : abs(length(p) - ra)) - rb;
}
// Vesica (lens): intersection of two circles of radius r whose centers sit at (+-d, 0). Points along Y. Needs d < r.
float sdVesica(vec2 p, float r, float d) {
    p = abs(p);
    float b = sqrt(r * r - d * d);
    return ((p.y - b) * d > p.x * b) ? length(p - vec2(0.0, b))
                                     : length(p - vec2(-d, 0.0)) - r;
}
// Unsigned distance to a quadratic Bezier curve A-B-C. Solves the closest-point cubic analytically. Falls back to a segment when the curve degenerates to a line. Float error in the cubic solve is about 1e-4.
float sdQuadraticBezier(vec2 pos, vec2 A, vec2 B, vec2 C) {
    vec2 a = B - A;
    vec2 b = A - 2.0 * B + C;
    vec2 c = a * 2.0;
    vec2 d = A - pos;
    float bb = dot(b, b);
    if (bb < 1e-10) return sdSegment(pos, A, C);
    float kk = 1.0 / bb;
    float kx = kk * dot(a, b);
    float ky = kk * (2.0 * dot(a, a) + dot(d, b)) / 3.0;
    float kz = kk * dot(d, a);
    float pp = ky - kx * kx;
    float q = kx * (2.0 * kx * kx - 3.0 * ky) + kz;
    float h = q * q + 4.0 * pp * pp * pp;
    float res;
    if (h >= 0.0) {
        h = sqrt(h);
        vec2 x = (vec2(h, -h) - q) / 2.0;
        vec2 uv = sign(x) * pow(abs(x), vec2(1.0 / 3.0));
        float t = clamp(uv.x + uv.y - kx, 0.0, 1.0);
        res = dot2(d + (c + b * t) * t);
    } else {
        float z = sqrt(-pp);
        float v = acos(clamp(q / (pp * z * 2.0), -1.0, 1.0)) / 3.0;
        float m = cos(v);
        float n = sin(v) * 1.7320508;
        vec2 t = clamp(vec2(m + m, -n - m) * z - kx, 0.0, 1.0);
        res = min(dot2(d + (c + b * t.x) * t.x), dot2(d + (c + b * t.y) * t.y));
    }
    return sqrt(res);
}

// ---- shader-skills library: operators ----
// Shape a with shape b cut out of it.
float opSubtract(float a, float b) { return max(a, -b); }
// Smooth union (polynomial, C1). Blends where |a - b| < k, with a max bulge of k/4.
float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}
// Smooth intersection, the mirror of smin.
float smax(float a, float b, float k) { return -smin(-a, -b, k); }
// Extrude a 2D distance d2 (evaluated at p.xy) along Z by half-length h.
float opExtrude(vec3 p, float d2, float h) {
    vec2 w = vec2(d2, abs(p.z) - h);
    return min(max(w.x, w.y), 0.0) + length(max(w, 0.0));
}

// ---- shader-skills library: domain ----
// Cell index for repetition with period s (integer-valued; use with hash functions).
float domRepeatId(float p, float s) { return floor(p / s + 0.5); }
vec2 domRepeatId(vec2 p, vec2 s) { return floor(p / s + 0.5); }
vec3 domRepeatId(vec3 p, vec3 s) { return floor(p / s + 0.5); }
// Infinite repetition with period s. Returns the local coordinate centered in its cell. Exact only while each instance stays inside its own cell. For instances that vary per cell or overhang, evaluate the 2 or 3 neighboring cells too (see references/sdf-library-guide.md).
float domRepeat(float p, float s) { return p - s * floor(p / s + 0.5); }
vec2 domRepeat(vec2 p, vec2 s) { return p - s * floor(p / s + 0.5); }
vec3 domRepeat(vec3 p, vec3 s) { return p - s * floor(p / s + 0.5); }
// Repetition limited to cells -lim..+lim on each axis (2*lim + 1 copies).
vec2 domRepeatLimited(vec2 p, vec2 s, vec2 lim) { return p - s * clamp(floor(p / s + 0.5), -lim, lim); }
vec3 domRepeatLimited(vec3 p, vec3 s, vec3 lim) { return p - s * clamp(floor(p / s + 0.5), -lim, lim); }
// Polar repetition into n sectors around the origin. Returns the point rotated into the sector centered on +X. Single evaluation: exact for shapes symmetric about their sector's center line. For asymmetric or per-sector-varying shapes, evaluate this sector and its neighbor and take the min (see references/sdf-library-guide.md).
vec2 domPolar(vec2 p, float n) {
    if (dot(p, p) < 1e-20) return p;
    float sector = TAU / n;
    float id = floor(atan(p.y, p.x) / sector + 0.5);
    return rot2(-id * sector) * p;
}
// Sector index in [0, n) for domPolar.
float domPolarId(vec2 p, float n) {
    if (dot(p, p) < 1e-20) return 0.0;
    float sector = TAU / n;
    return mod(floor(atan(p.y, p.x) / sector + 0.5), n);
}

// ---- shader-skills library: raymarch ----
#define ZERO (min(iFrame, 0))
vec2 map(vec3 p);
const int RAYMARCH_MAX_STEPS = 256;
// Surface normal from 4 tetrahedral samples (cheaper than 6 central differences, and still centered). eps should scale with distance, e.g. 0.0005 * t: that filters distant detail and avoids sparkling.
vec3 calcNormal(vec3 p, float eps) {
    vec3 n = vec3(0.0);
    for (int i = ZERO; i < 4; i++) {
        vec3 e = 0.5773 * (2.0 * vec3((((i + 3) >> 1) & 1), ((i >> 1) & 1), (i & 1)) - 1.0);
        n += e * map(p + e * eps).x;
    }
    return normalize(n);
}
// Ambient occlusion from 5 distance samples along the normal. Compares the expected distance with the actual one. scale is the sampling reach in scene units (about 0.12 for a unit-sized object). Returns 0 (occluded) .. 1 (open).
float calcAO(vec3 p, vec3 n, float scale) {
    float occ = 0.0;
    float weight = 1.0;
    for (int i = ZERO; i < 5; i++) {
        float h = 0.01 + scale * float(i) / 4.0;
        float d = map(p + h * n).x;
        occ += (h - d) * weight;
        weight *= 0.95;
    }
    return clamp(1.0 - 3.0 * occ / max(scale / 0.12, 1e-3), 0.0, 1.0);
}

// ---- shader-skills library: shading ----
// Schlick Fresnel. u is VoH for lights and NoV for environment reflections and rims. f0 = 0.04 for dielectrics (plastic, skin, stone, water ~0.02); for metals f0 = base color.
vec3 fresnelSchlick(float u, vec3 f0) {
    float m = clamp(1.0 - u, 0.0, 1.0);
    float m2 = m * m;
    return f0 + (1.0 - f0) * (m2 * m2 * m);
}
// GGX / Trowbridge-Reitz normal distribution. alpha = roughness^2.
float distributionGGX(float NoH, float alpha) {
    float a2 = alpha * alpha;
    float d = NoH * NoH * (a2 - 1.0) + 1.0;
    return a2 / (PI * d * d);
}
// Height-correlated Smith visibility. Already contains the 1 / (4 NoL NoV) term.
float visibilitySmithGGX(float NoV, float NoL, float alpha) {
    float a2 = alpha * alpha;
    float gv = NoL * sqrt(NoV * NoV * (1.0 - a2) + a2);
    float gl = NoV * sqrt(NoL * NoL * (1.0 - a2) + a2);
    return 0.5 / max(gv + gl, 1e-6);
}
// Microfacet specular for one light: pi * D * V * F * NoL (artist units). roughness is perceptual, in [0,1].
vec3 specularGGX(vec3 n, vec3 v, vec3 l, float roughness, vec3 f0) {
    vec3 h = normalize(v + l);
    float NoL = clamp(dot(n, l), 0.0, 1.0);
    float NoV = max(dot(n, v), 1e-4);
    float NoH = clamp(dot(n, h), 0.0, 1.0);
    float VoH = clamp(dot(v, h), 0.0, 1.0);
    float alpha = max(roughness, 0.045);
    alpha *= alpha;
    return PI * distributionGGX(NoH, alpha) * visibilitySmithGGX(NoV, NoL, alpha) * fresnelSchlick(VoH, f0) * NoL;
}
// Complete metallic-roughness shading for one light (diffuse + specular, NoL included, artist units). Multiply by light color and shadow. Keep albedo around 0.05-0.7 (linear); brighten lights, not albedo.
vec3 shadePBR(vec3 n, vec3 v, vec3 l, vec3 albedo, float roughness, float metallic) {
    vec3 f0 = mix(vec3(0.04), albedo, metallic);
    float NoL = clamp(dot(n, l), 0.0, 1.0);
    vec3 F = fresnelSchlick(max(dot(n, v), 0.0), f0);
    vec3 diffuse = albedo * (1.0 - metallic) * (1.0 - F) * NoL;
    return diffuse + specularGGX(n, v, l, roughness, f0);
}
// Split-sum environment specular without a lookup texture (Karis 2014, after Lazarov). Multiply by the sky or environment color in the reflection direction.
vec3 envBRDFApprox(vec3 f0, float NoV, float roughness) {
    vec4 r = roughness * vec4(-1.0, -0.0275, -0.572, 0.022) + vec4(1.0, 0.0425, 1.04, -0.04);
    float a = min(r.x * r.x, exp2(-9.28 * NoV)) * r.x + r.y;
    vec2 ab = vec2(-1.04, 1.04) * a + r.zw;
    return f0 * ab.x + ab.y;
}
// Energy-conserving wrap diffuse: light wraps past the terminator by w (0 = Lambert, 0.5 = soft).
float wrapDiffuse(vec3 n, vec3 l, float w) {
    return max((dot(n, l) + w) / ((1.0 + w) * (1.0 + w)), 0.0);
}
// Hemisphere light: sky color from above blended to ground color from below.
vec3 hemisphereLight(vec3 n, vec3 skyColor, vec3 groundColor) {
    return mix(groundColor, skyColor, 0.5 + 0.5 * n.y);
}
// Fast translucency (Barre-Brisebois and Bouchard 2011): light passing through thin parts, seen from the back. distortion bends the light along the normal (0.2-0.5). thickness is 0 (thin) .. 1 (thick); see sdfThickness.
float translucency(vec3 n, vec3 v, vec3 l, float distortion, float power, float thickness) {
    vec3 h = normalize(l + n * distortion);
    return pow(clamp(dot(v, -h), 0.0, 1.0), power) * (1.0 - thickness);
}

// ---- shader-skills library: water ----
// Exact unpolarized dielectric Fresnel for a positive incident cosine and positive refractive indices. Returns 1 for total internal reflection. Caller chooses etaIncident/etaTransmitted for the ray's side.
float fresnelDielectric(float cosIncident, float etaIncident, float etaTransmitted) {
    float ci = clamp(abs(cosIncident),0.0,1.0);
    float ei = max(etaIncident,0.000001), et = max(etaTransmitted,0.000001);
    if (abs(ei-et)<0.0000001) return 0.0;
    float sinT2 = (ei*ei)/(et*et)*max(0.0,1.0-ci*ci);
    if (sinT2>=1.0) return 1.0;
    float ct = sqrt(max(0.0,1.0-sinT2));
    float rs = (ei*ci-et*ct)/max(ei*ci+et*ct,0.000001);
    float rp = (et*ci-ei*ct)/max(et*ci+ei*ct,0.000001);
    return clamp(0.5*(rs*rs+rp*rp),0.0,1.0);
}

// ---- shader-skills library: color ----
// Exact sRGB decode (EOTF): encoded [0,1] -> linear.
vec3 srgbToLinear(vec3 c) {
    c = max(c, 0.0);
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}
// Exact sRGB encode (OETF): linear -> display [0,1]. Apply exactly once, after tonemapping. pow(c, 1/2.2) is visibly wrong near black (0.001 encodes to 0.013 here vs 0.043 with 2.2).
vec3 linearToSrgb(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

// ---- shader-skills library: tonemap ----
// AgX: log encoding plus a sigmoid inside an inset/outset gamut. Mid-grey 0.18 maps to about 0.5 display. Minimal implementation after Troy Sobotka's AgX and Benjamin Wrensch's polynomial fit (both MIT).
vec3 tonemapAgX(vec3 c) {
    const mat3 inset = mat3(0.842479062253094, 0.0423282422610123, 0.0423756549057051,
                            0.0784335999999992, 0.878468636469772, 0.0784336,
                            0.0792237451477643, 0.0791661274605434, 0.879142973793104);
    const mat3 outset = mat3(1.19687900512017, -0.0528968517574562, -0.0529716355144438,
                             -0.0980208811401368, 1.15190312990417, -0.0980434501171241,
                             -0.0990297440797205, -0.0989611768448433, 1.15107367264116);
    const float minEv = -12.47393, maxEv = 4.026069;
    c = inset * max(c, 0.0);
    c = clamp((log2(max(c, 1e-10)) - minEv) / (maxEv - minEv), 0.0, 1.0);
    vec3 x2 = c * c, x4 = x2 * x2;
    c = 15.5 * x4 * x2 - 40.14 * x4 * c + 31.96 * x4 - 6.868 * x2 * c + 0.4298 * x2 + 0.1191 * c - 0.00232;
    c = outset * c;
    return pow(max(c, 0.0), vec3(2.2));
}

// ---- shader-skills library: volume ----
// Henyey-Greenstein phase function. g in (-1, 1): > 0 forward (silver linings), < 0 backward.
float phaseHG(float mu, float g) {
    float g2 = g * g;
    return (1.0 - g2) / (4.0 * PI * pow(max(1.0 + g2 - 2.0 * g * mu, 1e-6), 1.5));
}
// Two-lobe Henyey-Greenstein: a forward lobe gF and a backward lobe gB, mixed by w (weight of the forward lobe). Keeps the silver lining while clouds lit from behind the camera still show detail.
float phaseDualHG(float mu, float gF, float gB, float w) {
    return mix(phaseHG(mu, gB), phaseHG(mu, gF), w);
}
// Cornette-Shanks phase (a better-normalized Mie approximation). g = 0.8 for atmospheric haze.
float phaseCornetteShanks(float mu, float g) {
    float g2 = g * g;
    return 3.0 / (8.0 * PI) * (1.0 - g2) * (1.0 + mu * mu)
         / ((2.0 + g2) * pow(max(1.0 + g2 - 2.0 * g * mu, 1e-6), 1.5));
}
// Beer-Powder lighting term for clouds: 2 e^-d (1 - e^-2d), where d is optical depth toward the sun. Darkens cloud edges that face the light like powdered sugar. Not energy-conserving; use it on the direct term only.
float beerPowder(float d) { return 2.0 * exp(-d) * (1.0 - exp(-2.0 * d)); }
// One energy-conserving step of volume integration. sigmaT is extinction per unit length (RGB for tinted media), inScatter is in-scattered radiance at this point (including sigmaS, phase and light), ds is step length. Accumulates into radiance and transmittance. Stable for dense media, unlike radiance += T * S * ds.
void volumeStep(inout vec3 radiance, inout vec3 transmittance, vec3 sigmaT, vec3 inScatter, float ds) {
    vec3 stepT = exp(-sigmaT * ds);
    vec3 integral = (inScatter - inScatter * stepT) / max(sigmaT, vec3(1e-7));
    radiance += transmittance * integral;
    transmittance *= stepT;
}

// ---- shader-skills library: atmosphere ----
// Sun disk with antialiased edge and limb darkening (Neckel 1996). angularRadius in radians (the real sun is 0.00476; art often uses 3-10x). pixelAngle is the angular size of a pixel (about 2 / (iResolution.y * focal)). Returns a 0..1 shape tinted by limb darkening; multiply by a bright sun color (10-50).
vec3 sunDisk(vec3 rd, vec3 sunDir, float angularRadius, float pixelAngle) {
    float ang = acos(clamp(dot(rd, sunDir), -1.0, 1.0));
    float edge = 1.0 - smoothstep(angularRadius - pixelAngle, angularRadius + pixelAngle, ang);
    float r = clamp(ang / angularRadius, 0.0, 1.0);
    float muLimb = sqrt(max(1.0 - r * r, 0.0));
    vec3 limb = pow(vec3(muLimb), vec3(0.397, 0.503, 0.652));
    return edge * limb;
}

// ---- shader-skills library: post ----
// Subpixel offset in [-0.5, 0.5)^2 for sample i of a supersampling loop (R2 low-discrepancy sequence). Better coverage than a regular grid for any sample count.
vec2 aaOffset(int i) {
    return fract(0.5 + float(i) * vec2(0.7548776662, 0.5698402910)) - 0.5;
}
// Natural (cos^4) vignette for a pinhole camera: uv is the screen point, focal the camera focal length. Wider lenses vignette more. Multiply HDR color before tonemapping.
float vignette(vec2 uv, float focal) {
    float f2 = focal * focal;
    float k = f2 / (f2 + dot(uv, uv));
    return k * k;
}
// Triangular-PDF dither of +-1 LSB for 8-bit output. Add AFTER linearToSrgb, right before writing fragColor.
vec3 ditherTPDF(vec2 fragCoord, int frame) {
    vec2 r = hash22(vec2(floor(fragCoord) + 7919.0 * float(frame % 1024)));
    return vec3((r.x + r.y - 1.0) / 255.0);
}

// ---- shader-skills library: debug ----
// Distance field as contour bands: warm outside, cool inside, white zero line. Bands are 0.1 units apart.
vec3 debugDistance(float d) {
    vec3 col = (d > 0.0) ? vec3(0.9, 0.6, 0.3) : vec3(0.4, 0.7, 0.85);
    col *= 1.0 - exp(-4.0 * abs(d));
    col *= 0.8 + 0.2 * cos(TAU * d / 0.1);
    return mix(col, vec3(1.0), 1.0 - smoothstep(0.0, 0.01, abs(d)));
}
// Normal as RGB.
vec3 debugNormal(vec3 n) { return 0.5 + 0.5 * n; }
// Distinct color per integer id.
vec3 debugIdColor(float id) {
    return 0.55 + 0.45 * cos(TAU * (0.618034 * id + vec3(0.0, 0.33, 0.67)));
}
// Heat ramp for a value in [0,1]: black, blue, magenta, orange, yellow, white.
vec3 debugHeat(float t) {
    t = clamp(t, 0.0, 1.0);
    return clamp(vec3(1.5 * t, 1.6 * t * t * t - 0.1, 0.9 * sin(PI * t) + 0.2 * t * t), 0.0, 1.0);
}

// ---- shader ----
const float LOOP_LEN        = 48.0;  // Spatial repeat period along +Z (meters)
const float CAM_SPEED       = 2.4;   // Forward glide speed (m/s -> exact 20.0s loop)
const float CAM_Z0          = -2.85; // Hero frame start Z (frames foreground lantern pair at z=0)
const float CAM_FOCAL       = 1.24;  // Cinematic wide-angle focal length
const float EXPOSURE        = 1.04;  // Linear HDR exposure before AgX tonemapping

// Palace setback from bridge centerline (reveals left cloud canyon & bridge arches!)
const float PALACE_OFFSET_X = 2.8;

// Low golden-hour sun ahead & slightly right of center (matches reference)
const vec3  SUN_DIR         = normalize(vec3(0.11, 0.19, 0.975));
const vec3  SUN_COLOR       = vec3(6.8, 3.65, 1.28);
const vec3  SKY_FILL        = vec3(0.18, 0.30, 0.58);
const vec3  CLOUD_BOUNCE    = vec3(0.42, 0.28, 0.20);

// Floating Citadel Island periodic placement (repeats every LOOP_LEN = 48.0m)
// Positioned at x = +11.8 (always >= 3m clear of bridge & > 10m clear of camera)
const float ISLAND_Z_OFFSET = 44.0;
const vec2  ISLAND_XY       = vec2(11.8, 3.6);
const float ISLAND_SCALE    = 0.52;

// --- PART 1: LANTERN & CRYSTAL PEDESTAL ---


// Art controls
const float LP_TOTAL_HEIGHT = 1.77;
const vec3  LP_FLAME_CENTER = vec3(0.0, 1.258, 0.0);
const vec3  LP_STUDIO_BG    = vec3(0.36, 0.42, 0.52);

// ----------------------------------------------------------------------------
// Internal SDF Helpers (prefixed lp_ to prevent collisions in master shader)
// ----------------------------------------------------------------------------

// Architectural chamfered octagonal prism centered at origin
// r = inradius (apothem), h = half-height, c = 45-deg edge chamfer, rnd = micro-round
float lp_sdOctPrism(vec3 p, float r, float h, float c, float rnd) {
    vec2 q = domPolar(p.xz, 8.0);
    float dx = q.x - (r - rnd);
    float dy = abs(p.y) - (h - rnd);
    float dBox = length(max(vec2(dx, dy), 0.0)) + min(max(dx, dy), 0.0);
    float dCham = (dx + dy + c) * 0.70710678;
    return max(dBox, dCham) - rnd;
}

// Tapered octagonal frustum (inradius r1 at y = -h, r2 at y = +h)
float lp_sdOctFrustum(vec3 p, float r1, float r2, float h, float rnd) {
    vec2 q = domPolar(p.xz, 8.0);
    float t = clamp((p.y + h) / max(2.0 * h, 1e-4), 0.0, 1.0);
    float r = mix(r1, r2, t);
    float slope = (r2 - r1) / max(2.0 * h, 1e-4);
    float invLen = inversesqrt(1.0 + slope * slope);
    float dSide = (q.x - (r - rnd)) * invLen;
    float dCap  = abs(p.y) - (h - rnd);
    return max(dSide, dCap) - rnd;
}

// Octagonal torus / molding ring around Y at inradius r, height y0
float lp_sdOctRing(vec3 p, float r, float y0, vec2 section) {
    vec2 q = domPolar(p.xz, 8.0);
    vec2 d = abs(vec2(q.x - r, p.y - y0)) - section;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// Helper to combine (dist, matId)
vec2 lp_minMat(vec2 a, vec2 b) {
    return (a.x < b.x) ? a : b;
}

// ----------------------------------------------------------------------------
// Exported Geometry: Ornate Gold Lantern & Faceted Crystal Pedestal
// Local space: base rests at y = 0.0, total height ~1.77m
// ----------------------------------------------------------------------------
vec2 sdLanternPost(vec3 p) {
    // Conservative bounding cylinder early-exit (r = 0.39, y in [-0.02, 1.82])
    float dBound = sdCylinder(p - vec3(0.0, 0.90, 0.0), 0.92, 0.39);
    if (dBound > 0.25) {
        return vec2(dBound, 0.0);
    }

    vec2 res = vec2(1e5, 0.0);

    // Polar-folded coordinates (8-fold octagonal symmetry)
    vec2 pq = domPolar(p.xz, 8.0);
    float az = abs(pq.y); // distance from face centerline toward corner
    float rCyl = length(p.xz);

    // ========================================================================
    // 1. STEPPED OCTAGONAL VEINED WHITE MARBLE BASE (y = 0.00 .. 0.156)
    // ========================================================================
    if (p.y < 0.26) {
        float dBaseLow  = lp_sdOctPrism(p - vec3(0.0, 0.046, 0.0), 0.336, 0.046, 0.014, 0.0025);
        float dBaseHigh = lp_sdOctPrism(p - vec3(0.0, 0.122, 0.0), 0.286, 0.036, 0.012, 0.0025);
        float dMarbleBase = min(dBaseLow, dBaseHigh);
        res = lp_minMat(res, vec2(dMarbleBase, 1.0));
    }

    // ========================================================================
    // 2. OCTAGONAL FACETED CRYSTAL PEDESTAL & GOLD GOTHIC FRAME (y = 0.15 .. 0.85)
    // ========================================================================
    if (p.y > 0.10 && p.y < 0.92) {
        // --- 2a. Gold bottom & top pedestal plinth moldings ---
        float dGoldMold = 1e5;
        // Stepped gold foot on top of marble base (y = 0.156 .. 0.198)
        dGoldMold = min(dGoldMold, lp_sdOctPrism(p - vec3(0.0, 0.166, 0.0), 0.254, 0.011, 0.005, 0.002));
        dGoldMold = min(dGoldMold, lp_sdOctPrism(p - vec3(0.0, 0.184, 0.0), 0.238, 0.010, 0.004, 0.002));
        // Thin gold necking ring under marble cap (y = 0.828 .. 0.844)
        dGoldMold = min(dGoldMold, lp_sdOctPrism(p - vec3(0.0, 0.835, 0.0), 0.236, 0.008, 0.003, 0.002));

        // --- 2b. Gothic Double-Arch Frame & Spandrel Ornaments ---
        float R_face = 0.214;
        float halfW  = R_face * 0.41421356; // tan(PI / 8)
        float yMid   = 0.510;
        float yHalf  = 0.320;
        float ay     = abs(p.y - yMid);

        // Pointed Gothic arch curve in (az, ay) plane:
        // Springing at (az = halfW, ay = 0.195), apex at (az = 0, ay = 0.312)
        float archDist = length(vec2(az + 0.0324, max(ay, 0.195) - 0.195)) - 0.1214;

        // Vertical corner mullions + Gothic arch rib (continuous C1)
        float dArchTube  = length(vec2(pq.x - (R_face + 0.008), archDist)) - 0.0082;
        // Secondary inner beaded gold trim
        float dInnerBead = length(vec2(pq.x - (R_face + 0.004), archDist + 0.0095)) - 0.0042;
        float dFrame = min(dArchTube, dInnerBead);
        dFrame = max(dFrame, ay - yHalf);

        // Solid gold backing in the triangular spandrels outside the Gothic arch
        float dSpandrel = max(pq.x - (R_face + 0.002), -archDist);
        dSpandrel = max(dSpandrel, ay - (yHalf - 0.002));
        dSpandrel = max(dSpandrel, -(pq.x - (R_face - 0.030)));

        // Ornate gold fleur-de-lis / acanthus leaf in BOTTOM spandrels (straddling corner az = halfW)
        float cz = halfW - az; // 0 at corner, increasing toward face center
        float dOrn = 1e5;
        if (p.y < yMid) {
            // Bold raised central petal along corner
            float by = p.y - 0.246;
            float petalC = length(vec2(cz * 1.45, by * 0.65)) - 0.017;
            // Two sculpted flaring side acanthus leaves
            vec2 sPos = vec2(cz - 0.022, p.y - 0.224);
            sPos = rot2(0.45) * sPos;
            float petalS = length(vec2(sPos.x * 1.3, sPos.y * 0.72)) - 0.013;
            // Horizontal tie-band across base of fleur-de-lis
            float tieBand = length(vec2(max(cz - 0.018, 0.0), (p.y - 0.214) * 1.6)) - 0.006;
            float leaf2D = min(petalC, min(petalS, tieBand));
            float dFleur = length(vec2(max(leaf2D, 0.0), max(abs(pq.x - (R_face + 0.009)) - 0.005, 0.0))) - 0.0025;
            dFleur = max(dFleur, -(p.y - 0.194));
            dOrn = min(dOrn, dFleur);
        } else {
            // Delicate top spandrel fleur-de-lis cross rosette
            float ty = p.y - 0.796;
            float rosV = length(vec2(cz * 1.6, ty * 0.75)) - 0.009;
            float rosH = length(vec2((cz - 0.010) * 1.1, ty * 1.7)) - 0.007;
            float ros2D = min(rosV, rosH);
            float dRos = length(vec2(max(ros2D, 0.0), max(abs(pq.x - (R_face + 0.008)) - 0.004, 0.0))) - 0.002;
            dOrn = min(dOrn, dRos);
        }

        float dGoldShaft = min(dGoldMold, min(dFrame, min(dSpandrel, dOrn)));
        res = lp_minMat(res, vec2(dGoldShaft, 2.0));

        // --- 2c. Faceted Diamond-Cut Crystal Shaft ---
        // Bold Baccarat-style diamond facets: ~2.3 diamonds wide per face, ~5.5 tall
        float u = pq.y;
        float v = p.y - yMid;
        vec2 dUV = vec2(u / 0.038 + v / 0.064, u / 0.038 - v / 0.064) * 0.5;
        vec2 cell = fract(dUV) - 0.5;
        // 4 crisp planar triangular facets meeting at each diamond apex
        float pyr = 0.5 - max(abs(cell.x), abs(cell.y));
        // Deep relief (0.0175) gives bold ~28-32 deg facet tilts for dazzling light play!
        float relief = 0.0175 * (pyr * 2.0 - 0.42);

        // Conservative Lipschitz factor (1.35) for steep facets
        float dCrystalFace = (pq.x - (R_face + relief)) / 1.35;
        float dCrystalCap  = ay - (yHalf - 0.006);
        float dCrystal     = max(dCrystalFace, dCrystalCap);
        dCrystal = max(dCrystal, archDist + 0.002);

        res = lp_minMat(res, vec2(dCrystal, 3.0));
    }

    // ========================================================================
    // 3. OCTAGONAL BEVELED WHITE MARBLE CAP (y = 0.840 .. 0.956)
    // ========================================================================
    if (p.y > 0.78 && p.y < 1.02) {
        float dCap = lp_sdOctPrism(p - vec3(0.0, 0.898, 0.0), 0.274, 0.056, 0.014, 0.0025);
        res = lp_minMat(res, vec2(dCap, 1.0));
    }

    // ========================================================================
    // 4. MOLDED GOLD COLLAR & STEPPED LANTERN BASE (y = 0.952 .. 1.095)
    // ========================================================================
    if (p.y > 0.91 && p.y < 1.15) {
        float dCollar = 1e5;
        // Turned circular gold plinth rings sitting on marble cap
        dCollar = min(dCollar, sdTorus(p - vec3(0.0, 0.968, 0.0), vec2(0.172, 0.016)));
        dCollar = min(dCollar, sdCylinder(p - vec3(0.0, 0.985, 0.0), 0.025, 0.162));
        dCollar = min(dCollar, sdTorus(p - vec3(0.0, 0.998, 0.0), vec2(0.156, 0.012)));
        // Concave scotia neck
        float dNeck = sdCylinder(p - vec3(0.0, 1.015, 0.0), 0.022, 0.140);
        dCollar = smin(dCollar, dNeck, 0.010);

        // Flared octagonal stepped lantern base cornice
        dCollar = min(dCollar, lp_sdOctFrustum(p - vec3(0.0, 1.045, 0.0), 0.160, 0.228, 0.022, 0.003));
        dCollar = min(dCollar, lp_sdOctPrism(p - vec3(0.0, 1.072, 0.0), 0.234, 0.009, 0.004, 0.002));
        dCollar = min(dCollar, lp_sdOctPrism(p - vec3(0.0, 1.088, 0.0), 0.205, 0.010, 0.003, 0.002));

        res = lp_minMat(res, vec2(dCollar, 2.0));
    }

    // ========================================================================
    // 5. OCTAGONAL GOLD LANTERN HOUSING, LOTUS CUP & FLAME (y = 1.09 .. 1.46)
    // ========================================================================
    if (p.y > 1.05 && p.y < 1.50) {
        // --- 5a. Lantern Gold Cage ---
        float R_cage  = 0.190;
        float hW_cage = R_cage * 0.41421356;
        float dCage   = 1e5;

        // 8 slender vertical corner mullions
        vec2 mPos = vec2(pq.x - R_cage, az - hW_cage);
        float dMullion = max(length(mPos) - 0.010, abs(p.y - 1.265) - 0.175);
        dCage = min(dCage, dMullion);

        // Decorative corner ring bosses at top and bottom of mullions
        float dBossBot = length(vec3(pq.x - R_cage, p.y - 1.114, az - hW_cage)) - 0.0145;
        float dBossTop = length(vec3(pq.x - R_cage, p.y - 1.385, az - hW_cage)) - 0.0135;
        dCage = min(dCage, min(dBossBot, dBossTop));

        // Pointed Gothic top window arch in each of the 8 faces (y = 1.352 .. 1.428)
        float wArch = length(vec2(az + 0.025, max(p.y, 1.352) - 1.352)) - 0.1037;
        float dWinArch = length(vec2(pq.x - (R_cage - 0.002), wArch)) - 0.007;
        dWinArch = max(dWinArch, -(p.y - 1.345));
        dWinArch = max(dWinArch, p.y - 1.438);
        dCage = min(dCage, dWinArch);

        // Upper spandrel triangle fill above window arch
        float dWinSpandrel = max(abs(pq.x - (R_cage - 0.004)) - 0.005, -wArch);
        dWinSpandrel = max(dWinSpandrel, -(p.y - 1.352));
        dWinSpandrel = max(dWinSpandrel, p.y - 1.435);
        dCage = min(dCage, dWinSpandrel);

        // Bottom window sill frame & top architrave frame
        dCage = min(dCage, lp_sdOctRing(p, R_cage, 1.102, vec2(0.012, 0.010)));
        dCage = min(dCage, lp_sdOctRing(p, R_cage, 1.434, vec2(0.014, 0.010)));

        // --- 5b. Inner Floor, Candle Saucer & Sculpted Golden Lotus Cup ---
        float dFloor  = sdCylinder(p - vec3(0.0, 1.096, 0.0), 0.010, 0.175);
        float dSaucer = sdCappedCone(p - vec3(0.0, 1.124, 0.0), 0.020, 0.064, 0.038);
        dSaucer = min(dSaucer, sdTorus(p - vec3(0.0, 1.142, 0.0), vec2(0.042, 0.0075)));

        // Outer ring of 8 sculpted flaring golden lotus petals (y = 1.14 .. 1.225)
        vec3 lp = vec3(pq.x - 0.044, p.y - 1.178, pq.y);
        lp.xy = rot2(-0.42) * lp.xy; // crisp outward flare!
        float pHeight = clamp((lp.y + 0.044) / 0.088, 0.0, 1.0);
        // Pointed crown-like lotus petal tapering to sharp tip at top
        float pWidth  = 0.0155 * sin(pHeight * PI) * pow(max(1.0 - pHeight * 0.65, 0.0), 0.7);
        float dPetal  = length(vec3(lp.x * 2.6, max(abs(lp.y) - 0.040, 0.0), max(abs(lp.z) - pWidth, 0.0))) - 0.0035;
        dPetal /= 2.6;

        // Inner upright ring of 8 petals rotated half a sector
        vec2 pq2 = domPolar(rot2(PI / 8.0) * p.xz, 8.0);
        vec3 lp2 = vec3(pq2.x - 0.032, p.y - 1.186, pq2.y);
        lp2.xy = rot2(-0.22) * lp2.xy;
        float pH2 = clamp((lp2.y + 0.042) / 0.084, 0.0, 1.0);
        float pW2 = 0.013 * sin(pH2 * PI) * pow(max(1.0 - pH2 * 0.6, 0.0), 0.7);
        float dPetal2 = length(vec3(lp2.x * 2.6, max(abs(lp2.y) - 0.037, 0.0), max(abs(lp2.z) - pW2, 0.0))) - 0.0032;
        dPetal2 /= 2.6;

        float dGoldLantern = min(dCage, min(dFloor, min(dSaucer, min(dPetal, dPetal2))));
        res = lp_minMat(res, vec2(dGoldLantern, 2.0));

        // --- 5c. Luminous Teardrop Flame (y = 1.175 .. 1.375) ---
        vec3 fp = p - vec3(0.0, 1.178, 0.0);
        float fh = clamp(fp.y / 0.192, 0.0, 1.0);
        // Graceful S-curve flame lick
        float sway  = 0.012 * sin(fh * PI * 1.45) * cos(iTime * 2.1 + 0.2);
        float swayZ = 0.006 * sin(fh * PI * 1.15) * sin(iTime * 1.7 + 0.5);
        fp.x -= sway * fh;
        fp.z -= swayZ * fh;
        // Plump teardrop belly nestled in lotus cup, tapering to sharp flame tip
        float fRad = 0.048 * pow(max(1.0 - fh, 0.0), 1.45) * sqrt(max(fh * 2.8 + 0.10, 0.0));
        float dFlame = (length(fp.xz) - fRad) * 0.76;
        dFlame = max(dFlame, max(-fp.y, fp.y - 0.194));
        res = lp_minMat(res, vec2(dFlame, 4.0));
    }

    // ========================================================================
    // 6. RIBBED GOLDEN DOMED ROOF & TURNED FINIAL SPIRE (y = 1.43 .. 1.77)
    // ========================================================================
    if (p.y > 1.40) {
        float dRoof = 1e5;

        // Overhanging stepped octagonal eave cornice (y = 1.435 .. 1.488)
        dRoof = min(dRoof, lp_sdOctFrustum(p - vec3(0.0, 1.454, 0.0), 0.200, 0.248, 0.018, 0.003));
        dRoof = min(dRoof, lp_sdOctPrism(p - vec3(0.0, 1.474, 0.0), 0.254, 0.007, 0.003, 0.002));
        dRoof = min(dRoof, lp_sdOctFrustum(p - vec3(0.0, 1.488, 0.0), 0.244, 0.214, 0.009, 0.002));

        // Octagonal bell-curved dome (y = 1.490 .. 1.612)
        float dt = clamp((p.y - 1.490) / 0.122, 0.0, 1.0);
        float domeR = 0.072 + 0.140 * sqrt(max(1.0 - dt * dt * 0.90, 0.08));
        float dDomeBody = (pq.x - domeR) * 0.52;
        dDomeBody = max(dDomeBody, max(-(p.y - 1.488), p.y - 1.614));
        dRoof = min(dRoof, dDomeBody);

        // 8 raised rounded gold ribs along the 8 octagon ridges of the dome
        float ribZ = abs(pq.y) - domeR * 0.41421356;
        float dRib = length(vec2(pq.x - (domeR + 0.0045), ribZ)) - 0.0082;
        dRib = max(dRib, max(-(p.y - 1.486), p.y - 1.616));
        dRoof = min(dRoof, dRib);

        // Ornamental corner beads on eave corners
        float eaveW = 0.236 * 0.41421356;
        float dEaveBead = length(vec3(pq.x - 0.236, p.y - 1.484, az - eaveW)) - 0.0085;
        dRoof = min(dRoof, dEaveBead);

        // Stepped circular finial collar (y = 1.610 .. 1.652)
        dRoof = min(dRoof, sdCappedCone(p - vec3(0.0, 1.622, 0.0), 0.012, 0.090, 0.068));
        dRoof = min(dRoof, sdTorus(p - vec3(0.0, 1.636, 0.0), vec2(0.056, 0.008)));
        dRoof = min(dRoof, sdCylinder(p - vec3(0.0, 1.648, 0.0), 0.012, 0.025));
        dRoof = min(dRoof, sdTorus(p - vec3(0.0, 1.654, 0.0), vec2(0.031, 0.0055)));

        // Turned onion bulb / urn (y = 1.656 .. 1.704)
        float dBulb = sdEllipsoid(p - vec3(0.0, 1.678, 0.0), vec3(0.045, 0.026, 0.045));
        dRoof = smin(dRoof, dBulb, 0.005);

        // Sleek concave-flared needle spire tip (y = 1.696 .. 1.775)
        float st = clamp((p.y - 1.696) / 0.079, 0.0, 1.0);
        float spireR = 0.025 * pow(max(1.0 - st, 0.0), 1.85) + 0.0018 * (1.0 - st);
        float dSpire = (rCyl - spireR) * 0.78;
        dSpire = max(dSpire, max(-(p.y - 1.695), p.y - 1.776));
        dRoof = smin(dRoof, dSpire, 0.004);

        res = lp_minMat(res, vec2(dRoof, 2.0));
    }

    return res;
}

// ----------------------------------------------------------------------------
// High-Contrast Studio Reflection Environment (essential for gold & crystal)
// ----------------------------------------------------------------------------
vec3 lp_sampleEnv(vec3 r, vec3 sunDir) {
    // Rich dark-to-bright studio lightroom contrast
    vec3 skyTop = srgbToLinear(vec3(0.62, 0.70, 0.84));
    vec3 skyMid = srgbToLinear(vec3(0.28, 0.33, 0.42));
    vec3 horizonDark = srgbToLinear(vec3(0.11, 0.13, 0.18));
    vec3 ground = srgbToLinear(vec3(0.16, 0.15, 0.14));

    vec3 env = mix(horizonDark, skyMid, smoothstep(-0.08, 0.25, r.y));
    env = mix(env, skyTop, smoothstep(0.25, 0.85, r.y));
    env = mix(ground, env, smoothstep(-0.45, -0.05, r.y));

    // Crisp overhead warm-white studio softbox (creates strong metallic bands)
    float softbox1 = smoothstep(0.68, 0.92, dot(r, sunDir));
    env += vec3(2.8, 2.35, 1.75) * softbox1;

    // Secondary warm specular lobe
    float keySpec = pow(max(dot(r, sunDir), 0.0), 28.0);
    env += vec3(2.6, 2.1, 1.45) * keySpec;

    // Cool rim strip light on left/back side
    vec3 rimDir = normalize(vec3(-0.78, 0.42, -0.35));
    float rimStrip = smoothstep(0.72, 0.94, dot(r, rimDir));
    env += vec3(0.75, 0.95, 1.35) * rimStrip;

    // Warm lower bounce card
    vec3 bounceDir = normalize(vec3(0.3, -0.35, 0.85));
    env += vec3(0.45, 0.32, 0.16) * pow(max(dot(r, bounceDir), 0.0), 4.0);
    return env;
}

// ----------------------------------------------------------------------------
// Exported Material 1: Veined Warm Cream-White Marble
// ----------------------------------------------------------------------------
vec3 shadeMarble(vec3 p, vec3 n, vec3 v) {
    // Seamless 3D-derived marble coordinates across octagonal slabs
    vec2 mp = p.xz * 4.2 + vec2(p.y * 5.0, -p.y * 3.6);
    vec2 qWarp, rWarp;
    float w = warpedFbm(mp, 0.92, 4, qWarp, rWarp);

    // Primary sharp branching veins via folded turbulence
    float t1 = turbulence(mp * 1.55 + 1.45 * qWarp, 4);
    float vLine1 = abs(sin((mp.x * 1.9 + mp.y * 1.3) + 4.4 * t1 + 1.6 * w));
    float veinPrimary = pow(1.0 - smoothstep(0.0, 0.13, vLine1), 2.0);

    // Fine hairline secondary veins
    float t2 = turbulence(mp * 3.6 - 1.2 * rWarp + vec2(3.7, -2.1), 4);
    float vLine2 = abs(sin((mp.x * 3.2 - mp.y * 2.5) + 5.2 * t2));
    float veinFine = pow(1.0 - smoothstep(0.0, 0.085, vLine2), 2.3) * 0.65;

    // Warm Calacatta marble palette (linear)
    vec3 baseCream = srgbToLinear(vec3(0.89, 0.85, 0.80));
    vec3 softCloud = srgbToLinear(vec3(0.76, 0.70, 0.64));
    vec3 veinWarm  = srgbToLinear(vec3(0.32, 0.24, 0.18));

    vec3 albedo = mix(baseCream, softCloud, smoothstep(-0.25, 0.50, w) * 0.50);
    albedo = mix(albedo, veinWarm, clamp(veinPrimary * 0.82 + veinFine * 0.55, 0.0, 0.90));

    float roughness = mix(0.24, 0.42, clamp(veinPrimary + veinFine, 0.0, 1.0));

    vec3 keyDir  = normalize(vec3(0.55, 0.78, 0.45));
    vec3 fillDir = normalize(vec3(-0.72, 0.38, 0.48));
    vec3 col = vec3(0.0);
    col += shadePBR(n, v, keyDir, albedo, roughness, 0.0) * vec3(1.65, 1.46, 1.22);
    col += shadePBR(n, v, fillDir, albedo, roughness, 0.0) * vec3(0.42, 0.52, 0.72);

    vec3 hemi = hemisphereLight(n, srgbToLinear(vec3(0.54, 0.60, 0.70)), srgbToLinear(vec3(0.28, 0.25, 0.23)));
    col += albedo * hemi * 0.50;

    float NoV = max(dot(n, v), 0.0);
    vec3 r = reflect(-v, n);
    vec3 envSpec = envBRDFApprox(vec3(0.048), NoV, roughness);
    col += envSpec * lp_sampleEnv(r, keyDir) * 0.48;

    // Warm downward glow from the lantern flame onto the marble cap
    vec3 toFlame = LP_FLAME_CENTER - p;
    float dFlame = length(toFlame);
    vec3 lFlame = toFlame / max(dFlame, 1e-4);
    float atten = 1.0 / (0.14 + dFlame * dFlame * 2.5);
    col += shadePBR(n, v, lFlame, albedo, roughness, 0.0) * vec3(3.4, 1.95, 0.65) * atten;

    return col;
}

// ----------------------------------------------------------------------------
// Exported Material 2: Burnished Antique Gold
// ----------------------------------------------------------------------------
vec3 shadeGold(vec3 p, vec3 n, vec3 v) {
    // Subtle micro-patina & hammered/brushed metal variation
    float patina = fbm(p * 18.0, 3, 2.0, 0.5) * 0.5 + 0.5;
    float micro  = fbm(p * 65.0, 2, 2.0, 0.5) * 0.5 + 0.5;

    // Rich warm burnished antique gold F0 (linear)
    vec3 goldBright = srgbToLinear(vec3(0.99, 0.74, 0.28));
    vec3 goldDeep   = srgbToLinear(vec3(0.74, 0.48, 0.14));
    vec3 albedo     = mix(goldDeep, goldBright, smoothstep(0.20, 0.80, patina));
    float roughness = clamp(0.19 + 0.11 * (1.0 - patina) + 0.04 * (micro - 0.5), 0.16, 0.34);
    float metallic  = 0.94;

    vec3 keyDir  = normalize(vec3(0.55, 0.78, 0.45));
    vec3 fillDir = normalize(vec3(-0.72, 0.38, 0.48));
    vec3 col = vec3(0.0);
    col += shadePBR(n, v, keyDir, albedo, roughness, metallic) * vec3(2.15, 1.82, 1.38);
    col += shadePBR(n, v, fillDir, albedo, roughness, metallic) * vec3(0.42, 0.54, 0.78);

    // High-contrast studio environment reflection (liquid-gold metallic sheen)
    float NoV = max(dot(n, v), 0.0);
    vec3 r = reflect(-v, n);
    vec3 f0 = mix(vec3(0.04), albedo, metallic);
    vec3 envSpec = envBRDFApprox(f0, NoV, roughness);
    vec3 envCol = lp_sampleEnv(r, keyDir);
    // Warm golden ambient bounce in shadows
    envCol += vec3(0.22, 0.14, 0.04) * (0.45 + 0.55 * n.y);
    col += envSpec * envCol * 1.05;

    // Strong warm golden illumination from the lantern flame inside!
    vec3 toFlame = LP_FLAME_CENTER - p;
    float dFlame = length(toFlame);
    vec3 lFlame = toFlame / max(dFlame, 1e-4);
    float atten = 1.0 / (0.025 + dFlame * dFlame * 4.2);
    col += shadePBR(n, v, lFlame, albedo, roughness, metallic) * vec3(5.8, 3.15, 0.88) * atten;

    return col;
}

// ----------------------------------------------------------------------------
// Exported Material 3: Prismatic Faceted Diamond-Cut Crystal
// ----------------------------------------------------------------------------
vec3 shadeCrystalFacet(vec3 p, vec3 n, vec3 v, vec3 sunDir, vec3 lanternGlowPos) {
    float NoV = max(dot(n, v), 0.0);

    // Recover diamond cell & sub-facet identity in polar face coordinates
    vec2 pq = domPolar(p.xz, 8.0);
    float faceId = domPolarId(p.xz, 8.0);
    vec2 dUV = vec2(pq.y / 0.038 + (p.y - 0.510) / 0.064, pq.y / 0.038 - (p.y - 0.510) / 0.064) * 0.5;
    vec2 cellId = floor(dUV);
    vec2 cellF  = fract(dUV) - 0.5;
    // Identify which of the 4 triangular sub-facets we are on (0..3)
    float subId = (abs(cellF.x) > abs(cellF.y))
        ? (cellF.x > 0.0 ? 0.0 : 1.0)
        : (cellF.y > 0.0 ? 2.0 : 3.0);

    // Unique per-facet optical hash (varies cleanly from triangle to triangle!)
    vec3 fSeed = hash33(vec3(cellId + vec2(faceId * 13.0, subId * 7.0), subId + faceId * 4.0));

    // High IOR cut lead crystal / diamond
    float fres = fresnelDielectric(NoV, 1.0, 1.88);
    vec3 r = reflect(-v, n);

    // Dispersive refracted rays for R, G, B
    vec3 refrR = refract(-v, n, 1.0 / 1.52);
    vec3 refrG = refract(-v, n, 1.0 / 1.68);
    vec3 refrB = refract(-v, n, 1.0 / 1.86);

    // Internal total-internal-reflection bounce off the angled back facets of the crystal shaft
    vec3 backTilt = normalize(vec3(fSeed.x - 0.5, (fSeed.y - 0.5) * 1.2, fSeed.z - 0.5));
    vec3 backN = normalize(-n + backTilt * 0.65);
    vec3 tirR = reflect(refrR, backN);
    vec3 tirG = reflect(refrG, backN);
    vec3 tirB = reflect(refrB, backN);

    // High-contrast studio environment through dispersed internal reflections
    vec3 envR = lp_sampleEnv(tirR, sunDir);
    vec3 envG = lp_sampleEnv(tirG, sunDir);
    vec3 envB = lp_sampleEnv(tirB, sunDir);
    vec3 internalEnv = vec3(envR.r, envG.g, envB.b);

    // Coherent physical crystal shading: driven primarily by 3D facet normal & view angle,
    // with subtle per-facet internal optical variation (~22%) so it reads as solid cut crystal!
    float nLight = dot(n, normalize(vec3(0.42, 0.58, 0.70)));
    float nSide  = dot(n, normalize(vec3(-0.65, -0.35, 0.65)));
    float facetVal = clamp(0.50 + 0.42 * nLight + 0.16 * nSide + 0.22 * (fSeed.x - 0.5), 0.0, 1.0);
    vec3 slateDeep  = srgbToLinear(vec3(0.24, 0.29, 0.40));
    vec3 slateMid   = srgbToLinear(vec3(0.52, 0.57, 0.67));
    vec3 silverHigh = srgbToLinear(vec3(0.95, 0.97, 1.00));

    vec3 crystalBase = mix(slateDeep, slateMid, smoothstep(0.14, 0.62, facetVal));
    crystalBase = mix(crystalBase, silverHigh, smoothstep(0.66, 0.92, facetVal));
    // Blend with internal refracted studio environment
    crystalBase = crystalBase * 0.62 + internalEnv * 0.34;

    // Crisp facet-edge bevel sparkle along diamond ridges
    float ridge = 1.0 - smoothstep(0.0, 0.085, abs(abs(cellF.x) - abs(cellF.y)));
    float outerEdge = smoothstep(0.43, 0.50, max(abs(cellF.x), abs(cellF.y)));
    float edgeSparkle = max(ridge, outerEdge) * (0.28 + 0.72 * fres);
    crystalBase += vec3(0.80, 0.88, 1.0) * edgeSparkle * 0.36;

    // Brilliant white-silver diamond flashes on facets catching the key light
    float keyFlash = pow(max(dot(tirG, sunDir), 0.0), 11.0) * (0.55 + 0.65 * fSeed.y);
    crystalBase += vec3(1.9, 2.0, 2.2) * keyFlash;

    // Refined prismatic chromatic dispersion (ice-cyan, lavender-violet, warm gold — no muddy green)
    float dispGate = smoothstep(0.68, 0.95, fSeed.z) * 0.55 + pow(max(dot(tirG, sunDir), 0.0), 5.0) * 0.95;
    float huePhase = dot(n, v) * 2.8 + p.y * 5.0 + fSeed.x * 0.85;
    vec3 dispCyan   = vec3(0.32, 0.82, 1.35);
    vec3 dispViolet = vec3(0.75, 0.48, 1.25);
    vec3 dispGold   = vec3(1.35, 0.85, 0.38);
    float hMix = fract(huePhase);
    vec3 spectral = (hMix < 0.5)
        ? mix(dispCyan, dispViolet, hMix * 2.0)
        : mix(dispViolet, dispGold, (hMix - 0.5) * 2.0);
    vec3 dispersion = spectral * dispGate * 0.78;

    // Coherent warm golden-amber candlelight refracting through the crystal shaft!
    vec3 toLantern = lanternGlowPos - p;
    float dLantern = length(toLantern);
    vec3 lLantern  = toLantern / max(dLantern, 1e-4);
    float warmAtten = 1.0 / (0.16 + dLantern * dLantern * 1.15);
    // Warm internal caustics concentrate smoothly on upward/inward-tilted facets & face edges
    float edgeWarmth = smoothstep(0.015, 0.082, abs(pq.y)) * 0.70 + 0.30;
    float warmAngle  = pow(max(dot(tirR, lLantern), 0.0), 2.5) * 1.25
                     + max(dot(n, lLantern), 0.0) * 0.55
                     + smoothstep(0.55, 0.92, fSeed.y) * 0.65;
    vec3 internalAmber = vec3(3.3, 1.48, 0.34) * warmAtten * warmAngle * edgeWarmth * 0.78;

    // Crisp exterior diamond specular from key & cool fill
    vec3 fillDir = normalize(vec3(-0.72, 0.38, 0.48));
    vec3 specKey  = specularGGX(n, v, sunDir, 0.04, vec3(0.16)) * vec3(2.8, 2.7, 2.6);
    vec3 specFill = specularGGX(n, v, fillDir, 0.065, vec3(0.14)) * vec3(0.85, 1.05, 1.45);

    // Combine: keep interior depth dominant (not washed out by fresnel)
    vec3 envReflect = lp_sampleEnv(r, sunDir);
    vec3 col = mix(crystalBase + dispersion + internalAmber, envReflect * 0.95, fres * 0.34);
    col += specKey + specFill;

    return col;
}


// --- PART 2: CURVED GOTHIC BRIDGE & GOLD FILIGREE ---

const float BRIDGE_LOOP_LEN     = 48.0;
const float BRIDGE_POST_SPACING = 6.0;
const float BRIDGE_HW           = 2.0;
const float BRIDGE_DECK_THICK   = 0.36;
const float BRIDGE_LIP_SCALE    = 0.85; // 1.0 / 1.18 to keep Lipschitz <= 1 under curve

// Curved centerline along Z (8 spans = 48.0m seamless loop)
float bridgeCenterX(float z) {
    return -4.2 * sin(z * (TAU / BRIDGE_LOOP_LEN));
}

// Helper: combine two vec2(dist, matId) by minimum distance
vec2 bridgeOpU(vec2 a, vec2 b) {
    return (a.x < b.x) ? a : b;
}

// Helper: 2D pointed Gothic arch opening SDF
// p.x = horizontal distance from arch center, p.y = y - y_spring
// w = half-span at springing, h = apex height above springing (h > w)
// Negative inside the opening, positive in solid masonry.
float bridgeSdGothicArch2D(vec2 p, float w, float h) {
    float c = (h * h - w * w) / (2.0 * w);
    float R = w + c;
    vec2 q = vec2(abs(p.x), p.y);
    if (q.y >= 0.0) {
        return length(vec2(q.x + c, q.y)) - R;
    }
    return q.x - w;
}

// Helper: 2D N-petal rosette flower SDF centered at origin
float bridgeSdRosette2D(vec2 p, float nPetals, float petalLen, float petalWid, float centerR) {
    vec2 q = domPolar(p, nPetals);
    // sdVesica points along Y; rotate 90 deg so petal points along +X
    vec2 qp = vec2(q.y, q.x - petalLen * 0.54);
    float r = (petalLen * petalLen * 0.25 + petalWid * petalWid) / max(2.0 * petalWid, 0.001);
    float dOffset = max(0.0, r - petalWid);
    float dPetal = sdVesica(qp, r, dOffset);
    float dCenter = length(p) - centerR;
    return min(dPetal, dCenter);
}

// Helper: 2D circular arc with arbitrary center and rotation
float bridgeSdArcRot(vec2 p, vec2 center, float angle, float halfAperture, float radius, float stroke) {
    vec2 q = rot2(-angle) * (p - center);
    vec2 sc = vec2(sin(halfAperture), cos(halfAperture));
    return sdArc(q, sc, radius, stroke);
}

// ============================================================================
// 1. Marble Deck Gold Filigree Scroll Borders (2D SDF)
// ============================================================================
// lxz = vec2(lx, z) in local bridge coordinates.
// Border strip occupies 1.25 <= |lx| <= 1.82.
float bridgeDeckGoldPattern(vec2 lxz) {
    float ax = abs(lxz.x);

    // Double thin gold trim rails on inner (1.26, 1.305) and outer (1.765, 1.81) edges
    float dRailIn1  = abs(ax - 1.260) - 0.013;
    float dRailIn2  = abs(ax - 1.302) - 0.008;
    float dRailOut1 = abs(ax - 1.768) - 0.008;
    float dRailOut2 = abs(ax - 1.810) - 0.013;
    float d = min(min(dRailIn1, dRailIn2), min(dRailOut1, dRailOut2));

    // Distance to scroll band interior
    float dBand = abs(ax - 1.535) - 0.222;
    if (dBand > d) {
        return d;
    }

    // Repeat along z with period 1.0m, alternating mirror every cell for flowing S-vine
    float cellId = domRepeatId(lxz.y, 1.0);
    float lz = domRepeat(lxz.y, 1.0);
    float flip = (mod(cellId, 2.0) < 0.5) ? 1.0 : -1.0;

    // Local 2D coordinates inside cell: u across strip [-0.22, 0.22], v along z [-0.5, 0.5]
    vec2 q = vec2((ax - 1.535) * flip, lz);

    // Primary sweeping C-scroll curling around the rosette pocket
    float dMainScroll = bridgeSdArcRot(q, vec2(-0.015, 0.02), -0.35, 2.25, 0.165, 0.019);
    // Inner tight volute curl wrapping around the 5-petal rosette
    float dInnerCurl  = bridgeSdArcRot(q, vec2(-0.025, 0.01), 1.65, 1.85, 0.095, 0.014);
    // Connecting S-stem linking seamlessly to adjacent cells along +-Z
    float dLinkTop    = bridgeSdArcRot(q, vec2(0.165, 0.36), -1.85, 0.95, 0.20, 0.017);
    float dLinkBot    = bridgeSdArcRot(q, vec2(-0.165, -0.36), 1.30, 0.95, 0.20, 0.017);
    // Acanthus leaf shoots & buds branching off the outer curve
    float dLeaf1      = bridgeSdArcRot(q, vec2(0.14, 0.15), -2.45, 0.85, 0.11, 0.012);
    float dLeaf2      = bridgeSdArcRot(q, vec2(-0.15, -0.18), 0.70, 0.80, 0.10, 0.011);
    float dBud1       = length(q - vec2(0.155, -0.22)) - 0.019;
    float dBud2       = length(q - vec2(-0.145, 0.28)) - 0.017;
    // 5-petal golden rosette tucked inside the main scroll curl
    float dRosette    = bridgeSdRosette2D(q - vec2(-0.025, 0.01), 5.0, 0.056, 0.021, 0.016);

    float dScroll = min(min(dMainScroll, dInnerCurl), min(dLinkTop, dLinkBot));
    dScroll = min(dScroll, min(min(dLeaf1, dLeaf2), min(dBud1, dBud2)));
    dScroll = min(dScroll, dRosette);

    // Clip scroll filigree strictly between inner and outer trim rails
    dScroll = max(dScroll, dBand);

    return min(d, dScroll);
}

// Smooth [0, 1] mask for raised gold filigree on the marble deck
float deckGoldMask(vec2 lxz) {
    float d = bridgeDeckGoldPattern(lxz);
    return 1.0 - smoothstep(-0.004, 0.004, d);
}

// Height relief (meters) on top of the marble deck: raised gold + subtle slab grooves
float deckRelief(vec2 lxz) {
    float dGold = bridgeDeckGoldPattern(lxz);
    float goldH = 0.016 * (1.0 - smoothstep(-0.006, 0.008, dGold));

    // Subtle horizontal marble slab seams every 1.2m in central walkway (|lx| < 1.25)
    float slabZ = abs(domRepeat(lxz.y, 1.2));
    float inWalkway = 1.0 - smoothstep(1.22, 1.25, abs(lxz.x));
    float groove = -0.004 * (1.0 - smoothstep(0.004, 0.012, slabZ)) * inWalkway;

    return goldH + groove;
}

// ============================================================================
// 2. Ornate Gold Filigree Railing Panel (Local Panel Space)
// ============================================================================
// Local space:
//   p.x = thickness axis (centered at 0)
//   p.y = vertical height [0.0 .. 0.90]
//   p.z = length axis [-1.30 .. +1.30] (total width 2.60m, 2 panels per 6m span)
vec2 sdBridgeRailingPanel(vec3 p) {
    float halfW = 1.28;

    // Conservative local bounding box early-out
    float dBound = sdBox(p - vec3(0.0, 0.45, 0.0), vec3(0.09, 0.47, halfW + 0.06));
    if (dBound > 0.14) {
        return vec2(dBound, 2.0);
    }

    // --- Molded Top Handrail (y = 0.80 .. 0.90) ---
    float dTopCap  = sdRoundBox(p - vec3(0.0, 0.876, 0.0), vec3(0.068, 0.024, halfW + 0.03), 0.010);
    float dTopNeck = sdRoundBox(p - vec3(0.0, 0.836, 0.0), vec3(0.052, 0.018, halfW + 0.015), 0.006);
    float dTopBead = sdRoundBox(p - vec3(0.0, 0.808, 0.0), vec3(0.040, 0.010, halfW), 0.005);
    float dTopRail = min(dTopCap, min(dTopNeck, dTopBead));

    // --- Molded Bottom Rail (y = 0.04 .. 0.11) ---
    float dBotBase = sdRoundBox(p - vec3(0.0, 0.058, 0.0), vec3(0.058, 0.020, halfW + 0.02), 0.007);
    float dBotTop  = sdRoundBox(p - vec3(0.0, 0.092, 0.0), vec3(0.042, 0.013, halfW), 0.005);
    float dBotRail = min(dBotBase, dBotTop);

    // --- Turned Vertical End Balusters (at |z| = halfW - 0.04) ---
    vec3 pb = vec3(p.x, p.y - 0.45, abs(p.z) - (halfW - 0.04));
    float dBalShaft   = sdCylinder(pb, 0.36, 0.026);
    float dBalCollar1 = sdTorus(vec3(pb.x, abs(pb.y) - 0.31, pb.z), vec2(0.028, 0.011));
    float dBalCollar2 = sdTorus(vec3(pb.x, abs(pb.y) - 0.27, pb.z), vec2(0.026, 0.008));
    float dBalMidBead = sdSphere(pb, 0.036);
    float dBaluster   = min(min(dBalShaft, dBalMidBead), min(dBalCollar1, dBalCollar2));

    float d = min(min(dTopRail, dBotRail), dBaluster);

    // --- Interior 2D Ornate Filigree (extruded in X) ---
    // Conservative sub-volume check so there is zero raymarch discontinuity
    float dFilBox = sdBox(p - vec3(0.0, 0.455, 0.0), vec3(0.055, 0.365, 1.22));
    if (dFilBox < d) {
        vec2 q = vec2(abs(p.z), p.y - 0.455);

        // 1. Central vertical fleur-de-lis / acanthus stem at u = 0
        float dStem      = sdSegment(q, vec2(0.0, -0.33), vec2(0.0, 0.31)) - 0.022;
        float dStemBead  = sdCircle(q - vec2(0.0, 0.16), 0.034);
        float dFleurTop  = sdVesica(q - vec2(0.0, 0.275), 0.095, 0.068);
        float dFleurSide = bridgeSdArcRot(q, vec2(0.088, 0.245), 0.45, 1.35, 0.075, 0.018);
        float dBaseCurl  = bridgeSdArcRot(q, vec2(0.118, -0.245), -1.85, 1.65, 0.084, 0.019);
        float dMidLeaf1  = bridgeSdArcRot(q, vec2(0.185, -0.02), 0.65, 1.05, 0.168, 0.019);
        float dMidLeaf2  = bridgeSdArcRot(q, vec2(0.145, -0.14), 0.35, 0.90, 0.118, 0.016);

        float dCenter = min(min(dStem, dStemBead), min(dFleurTop, dFleurSide));
        dCenter = min(dCenter, min(dBaseCurl, min(dMidLeaf1, dMidLeaf2)));

        // 2. Grand sweeping S/C-scrolls (left and right mirrored)
        float dUpperArch   = bridgeSdArcRot(q, vec2(0.56, -0.05), -0.05, 1.35, 0.39, 0.024);
        float dOuterCurve  = bridgeSdArcRot(q, vec2(0.66, 0.02), -1.55, 1.55, 0.365, 0.024);
        float dInnerSpiral = bridgeSdArcRot(q, vec2(0.64, -0.03), 0.55, 2.08, 0.225, 0.022);
        float dInnerAccent = bridgeSdArcRot(q, vec2(0.41, -0.11), 2.55, 1.10, 0.145, 0.018);

        // 3. Corner volute curls & side leaf flourish
        float dCornerTop = bridgeSdArcRot(q, vec2(1.06, 0.23), -0.85, 1.75, 0.088, 0.017);
        float dCornerBot = bridgeSdArcRot(q, vec2(1.08, -0.24), 2.35, 1.45, 0.085, 0.016);
        float dOuterLeaf = bridgeSdArcRot(q, vec2(0.96, 0.06), -0.45, 0.95, 0.14, 0.016);

        // 4. 8-petal golden rosette flower nestled inside the main scroll curl
        float dRosette = bridgeSdRosette2D(q - vec2(0.64, -0.03), 8.0, 0.130, 0.035, 0.034);

        float d2D = min(dCenter, min(dUpperArch, dOuterCurve));
        d2D = min(d2D, min(dInnerSpiral, dInnerAccent));
        d2D = min(d2D, min(min(dCornerTop, dCornerBot), dOuterLeaf));
        d2D = min(d2D, dRosette);

        // Clip filigree neatly inside the frame opening
        float dOpenClip = sdBox(q - vec2(0.605, 0.0), vec2(0.605, 0.352));
        d2D = max(d2D, dOpenClip);

        // Extrude in X with slight bevel rounding for rich specular catchlights
        float dExt = opExtrude(vec3(q, p.x), d2D, 0.024) - 0.008;
        float dRosetteBoss = sdSphere(vec3(p.x, q.y + 0.03, q.x - 0.64), 0.040);
        d = min(d, min(dExt, dRosetteBoss));
    }

    return vec2(d, 2.0);
}

// ============================================================================
// 3. Full Curved Gothic Bridge SDF (Deck + Railings + Arches + Piers + Tracery)
// ============================================================================
vec2 sdBridge(vec3 p) {
    // Transform into curved local bridge coordinates
    float lx = p.x - bridgeCenterX(p.z);
    float y  = p.y;
    float z  = p.z;
    float ax = abs(lx);

    // Tight outer bounding volume pruning
    float dEnv = sdBox(vec2(lx, y + 6.10), vec2(2.45, 8.15));
    if (dEnv > 0.25) {
        return vec2(dEnv * BRIDGE_LIP_SCALE, 1.0);
    }

    vec2 res = vec2(1e5, 1.0);

    // Repeat coordinates along Z:
    // Piers centered at z = n * 6.0; Arches centered at z = (n + 0.5) * 6.0
    float zPier  = domRepeat(z, BRIDGE_POST_SPACING);
    float zArch  = domRepeat(z - 0.5 * BRIDGE_POST_SPACING, BRIDGE_POST_SPACING);
    float azPier = abs(zPier);
    float azArch = abs(zArch);

    // ------------------------------------------------------------------------
    // A. Marble Bridge Deck Slab, Cornice, Gold Frieze & Deck Gold Scroll Borders
    // ------------------------------------------------------------------------
    float dDeckBox = sdBox(vec2(lx, y + 0.24), vec2(2.14, 0.36));
    if (dDeckBox < res.x) {
        // Main marble slab: y in [-0.36, 0.0], |lx| <= 2.02
        float dSlab = sdBox(vec2(lx, y + 0.18), vec2(BRIDGE_HW + 0.02, 0.18));

        // Subtle horizontal slab groove on top surface
        if (y > -0.04 && ax < 1.25) {
            float slabZ = abs(domRepeat(z, 1.2));
            float groove = 0.004 * (1.0 - smoothstep(0.004, 0.012, slabZ));
            dSlab += groove;
        }
        res = bridgeOpU(res, vec2(dSlab, 1.0));

        // Outer marble cornice overhang right below deck (y = -0.36 .. -0.41)
        float dCorniceMarble = sdBox(vec2(lx, y + 0.382), vec2(BRIDGE_HW + 0.075, 0.028));
        res = bridgeOpU(res, vec2(dCorniceMarble, 1.0));

        // Raised 3D gold filigree scrollwork border strips on top of deck
        float dDeckGoldBox = sdBox(vec2(ax - 1.535, y - 0.008), vec2(0.30, 0.026));
        if (dDeckGoldBox < res.x) {
            float dGold2D = bridgeDeckGoldPattern(vec2(lx, z));
            float dGold3D = opExtrude(vec3(lx, z, y - 0.007), dGold2D, 0.010) - 0.004;
            res = bridgeOpU(res, vec2(dGold3D, 2.0));
        }

        // Continuous gold molding & beaded oculus frieze proudly visible under cornice (y = -0.41 .. -0.56)
        float dFriezeBox = sdBox(vec2(ax - 2.02, y + 0.485), vec2(0.09, 0.085));
        if (dFriezeBox < res.x) {
            float dGoldBand1  = sdBox(vec2(ax - 2.035, y + 0.422), vec2(0.055, 0.015));
            float dGoldBand2  = sdBox(vec2(ax - 2.025, y + 0.545), vec2(0.050, 0.015));
            // Recessed backing strip + repeating gold oculus rings (period 0.24m)
            float zFrieze     = domRepeat(z, 0.24);
            float dFriezeRing = sdTorus(vec3(y + 0.484, ax - 2.045, zFrieze), vec2(0.036, 0.011));
            float dFriezeBead = sdSphere(vec3(ax - 2.048, y + 0.484, zFrieze), 0.015);
            float dFrieze     = min(min(dGoldBand1, dGoldBand2), min(dFriezeRing, dFriezeBead));
            res = bridgeOpU(res, vec2(dFrieze, 2.0));
        }
    }

    // ------------------------------------------------------------------------
    // B. Ornate Gold Filigree Railing Panels & Marble Railing Posts
    // ------------------------------------------------------------------------
    float dRailEnv = sdBox(vec2(ax - 1.92, y - 0.90), vec2(0.45, 0.98));
    if (dRailEnv < res.x) {
        // Two mirrored railing panels per 6.0m span (centered at zArch = +-1.34)
        float zPanel = abs(zArch) - 1.34;
        float dPanBox = sdBox(vec3(ax - 1.92, y - 0.45, zPanel), vec3(0.09, 0.47, 1.34));
        if (dPanBox < res.x) {
            vec2 rPanel = sdBridgeRailingPanel(vec3(ax - 1.92, y, zPanel));
            res = bridgeOpU(res, rPanel);
        }

        // Slim intermediate gold post at span midpoint (zArch = 0) between the 2 panels
        float dMidBox = sdBox(vec3(ax - 1.92, y - 0.46, zArch), vec3(0.10, 0.50, 0.10));
        if (dMidBox < res.x) {
            vec3 pm = vec3(ax - 1.92, y - 0.46, zArch);
            float dMidPost = sdRoundBox(pm, vec3(0.068, 0.46, 0.068), 0.012);
            float dMidCap  = sdRoundBox(pm - vec3(0.0, 0.46, 0.0), vec3(0.088, 0.026, 0.088), 0.008);
            res = bridgeOpU(res, vec2(min(dMidPost, dMidCap), 2.0));
        }

        // Ornate octagonal crystal-pedestal gold lantern posts at zPier = 0 (y = 0.0..1.77)
        float dPostBox = sdBox(vec3(ax - 1.92, y - 0.90, zPier), vec3(0.42, 0.94, 0.42));
        if (dPostBox < res.x) {
            vec2 dLantern = sdLanternPost(vec3(ax - 1.92, y, zPier));
            res = bridgeOpU(res, dLantern);
        }
    }

    // ------------------------------------------------------------------------
    // C. Pointed Gothic Marble Arches, Stepped Soffits & Openwork Spandrel Tracery
    // ------------------------------------------------------------------------
    float ySpring = -2.95;
    float archW   = 2.12;
    float archH   = 2.37;

    float dArchWallBox = sdBox(vec2(lx, y + 1.66), vec2(2.10, 1.34));
    if (dArchWallBox < res.x) {
        float dArch2D = bridgeSdGothicArch2D(vec2(zArch, y - ySpring), archW, archH);

        // Main marble arch spandrel wall (y = -2.95 .. -0.36, |lx| <= 1.98)
        float dWall = sdBox(vec2(lx, y + 1.66), vec2(1.98, 1.30));

        // Carve pointed Gothic arch opening with 3 stepped recessed soffit archivolts
        float dCutMain  = -dArch2D;
        float dCutStep1 = min(-(dArch2D - 0.10), ax - 1.76);
        float dCutStep2 = min(-(dArch2D - 0.19), ax - 1.87);
        float dArchCarve = max(dCutMain, max(dCutStep1, dCutStep2));
        dWall = max(dWall, dArchCarve);

        // Shallow triangular spandrel recess on outer facade (|lx| = 1.86..1.98)
        // inSpandrel > 0 strictly inside the triangular spandrel pocket
        float inSpandrel = min(min(dArch2D - 0.24, -(y + 0.57)), azPier - 0.58);
        float dSpandrelCarve = min(inSpandrel, ax - 1.85);
        dWall = max(dWall, dSpandrelCarve);

        res = bridgeOpU(res, vec2(dWall, 1.0));

        // --- Gold Arch Molding Trim, Keystone & Openwork Spandrel Tracery ---
        float dArchGoldBox = sdBox(vec2(ax - 1.90, y + 1.72), vec2(0.18, 1.26));
        if (dArchGoldBox < res.x) {
            // Raised gold trim rib outlining the outer Gothic arch curve
            float dArchTrim2D = abs(dArch2D - 0.19) - 0.022;
            dArchTrim2D = max(dArchTrim2D, -(y - ySpring));
            float dArchTrim = opExtrude(vec3(zArch, y, ax - 1.97), dArchTrim2D, 0.032) - 0.005;

            // Inner soffit gold accent bead
            float dInnerTrim2D = abs(dArch2D - 0.03) - 0.015;
            dInnerTrim2D = max(dInnerTrim2D, -(y - ySpring));
            float dInnerTrim = opExtrude(vec3(zArch, y, ax - 1.77), dInnerTrim2D, 0.022) - 0.004;

            // Gold keystone acanthus boss at arch apex (zArch = 0, y = -0.63)
            float dKeystone = sdSphere(vec3(ax - 1.96, y + 0.63, zArch), 0.082);

            float dArchGold = min(min(dArchTrim, dInnerTrim), dKeystone);

            // Ornate openwork gold tracery inside the triangular spandrel pockets!
            float dSpandrelBox = max(-inSpandrel, abs(ax - 1.92) - 0.07);
            if (dSpandrelBox < min(res.x, dArchGold)) {
                // Slender gold border frame tracing the triangular spandrel perimeter
                float dTriFrame2D = abs(inSpandrel - 0.025) - 0.015;

                // Openwork 6-petal Gothic floral medallion in the heart of the spandrel triangle
                vec2 spCenter = vec2(1.90, -1.06);
                vec2 qs = vec2(azArch, y) - spCenter;
                float dMedallion = bridgeSdRosette2D(qs, 6.0, 0.22, 0.036, 0.036);
                float dMedRing   = abs(length(qs) - 0.255) - 0.016;

                // Delicate openwork circular cusps in upper-inner and lower-outer corners
                vec2 qSub1 = vec2(azArch - 1.26, y + 0.78);
                float dSubRing1 = abs(length(qSub1) - 0.13) - 0.015;
                float dSubDot1  = length(qSub1) - 0.032;

                vec2 qSub2 = vec2(azArch - 2.16, y + 1.66);
                float dSubRing2 = abs(length(qSub2) - 0.13) - 0.015;
                float dSubDot2  = length(qSub2) - 0.032;

                float dTracery2D = min(dTriFrame2D, min(dMedallion, dMedRing));
                dTracery2D = min(dTracery2D, min(min(dSubRing1, dSubDot1), min(dSubRing2, dSubDot2)));
                dTracery2D = max(dTracery2D, -inSpandrel);

                float dTracery = opExtrude(vec3(azArch, y, ax - 1.92), dTracery2D, 0.038) - 0.004;
                dArchGold = min(dArchGold, dTracery);
            }

            res = bridgeOpU(res, vec2(dArchGold, 2.0));
        }
    }

    // ------------------------------------------------------------------------
    // D. Fluted Marble Piers, Blind-Arch Niches & Gold Acanthus Capitals
    // ------------------------------------------------------------------------
    float dPierEnv = sdBox(vec3(lx, y + 7.20, zPier), vec3(2.28, 6.95, 0.90));
    if (dPierEnv < res.x) {
        // 1. Upper Pier Pilaster (y = -2.70 .. -0.36) bridging between arch spandrels
        float dUpperBox = sdBox(vec3(lx, y + 1.54, zPier), vec3(2.10, 1.24, 0.62));
        if (dUpperBox < res.x) {
            float dUpperPil = sdRoundBox(vec3(lx, y + 1.54, zPier), vec3(2.04, 1.18, 0.56), 0.02);
            // Recessed pointed Gothic blind-arch niche on outer pier face
            float dNiche2D  = bridgeSdGothicArch2D(vec2(zPier, y + 1.95), 0.24, 0.62);
            float dNicheCut = max(max(dNiche2D, -(y + 2.42)), -(ax - 1.92));
            dUpperPil = max(dUpperPil, -dNicheCut);
            res = bridgeOpU(res, vec2(dUpperPil, 1.0));

            // Gold Gothic blind-arch trim + quatrefoil accent on outer pier face
            float dPierTrimBox = sdBox(vec3(ax - 2.02, y + 1.60, zPier), vec3(0.06, 0.95, 0.34));
            if (dPierTrimBox < res.x) {
                float dTrimNiche2D = abs(dNiche2D) - 0.017;
                dTrimNiche2D = max(dTrimNiche2D, -(y + 2.42));
                float dTrimNiche = opExtrude(vec3(zPier, y, ax - 2.02), dTrimNiche2D, 0.024) - 0.004;
                float dPierRos   = bridgeSdRosette2D(vec2(zPier, y + 0.92), 4.0, 0.13, 0.044, 0.028);
                float dPierRos3D = opExtrude(vec3(zPier, y, ax - 2.02), dPierRos, 0.022) - 0.004;
                res = bridgeOpU(res, vec2(min(dTrimNiche, dPierRos3D), 2.0));
            }
        }

        // 2. Gold Acanthus Pier Capital (y = -3.10 .. -2.56)
        float dCapBox = sdBox(vec3(lx, y + 2.84, zPier), vec3(2.20, 0.32, 0.78));
        if (dCapBox < res.x) {
            // Stepped marble abacus ledge right above capital
            float dAbacus = sdRoundBox(vec3(lx, y + 2.64, zPier), vec3(2.14, 0.065, 0.72), 0.015);
            res = bridgeOpU(res, vec2(dAbacus, 1.0));

            // Flared gold acanthus capital collar with vertical leaf fluting
            float capT   = clamp((y + 3.06) / 0.38, 0.0, 1.0);
            float flareX = mix(1.96, 2.12, capT * capT);
            float flareZ = mix(0.56, 0.70, capT * capT);
            float dCap   = sdRoundBox(vec3(lx, y + 2.87, zPier), vec3(flareX, 0.17, flareZ), 0.02);
            float flute  = 0.024 * sin(zPier * 26.0) * sin(lx * 14.0);
            dCap -= flute * smoothstep(0.0, 0.3, capT) * (1.0 - smoothstep(0.7, 1.0, capT));
            float dAstragal = sdRoundBox(vec3(lx, y + 3.06, zPier), vec3(2.03, 0.034, 0.62), 0.014);
            res = bridgeOpU(res, vec2(min(dCap, dAstragal), 2.0));
        }

        // 3. Lower Fluted Marble Pier Shaft & Stepped Plinth Base (y = -14.0 .. -2.95)
        float dShaftBox = sdBox(vec3(lx, y + 8.50, zPier), vec3(2.28, 5.60, 0.88));
        if (dShaftBox < res.x) {
            float dShaft = sdRoundBox(vec3(lx, y + 8.50, zPier), vec3(1.94, 5.55, 0.54), 0.025);

            // Clustered Gothic corner columns along the pier shaft
            vec3 pc = vec3(ax - 1.88, y + 8.50, azPier - 0.48);
            float dCornerCol = sdCylinder(pc, 5.55, 0.12);
            dShaft = min(dShaft, dCornerCol);

            // Recessed vertical Gothic blind-arch niches on outer pier faces
            float dShaftNiche2D = bridgeSdGothicArch2D(vec2(zPier, y + 3.85), 0.26, 0.55);
            float dShaftNiche   = max(max(dShaftNiche2D, -(y + 5.05)), -(ax - 1.82));
            dShaft = max(dShaft, -dShaftNiche);

            // Recessed vertical panel on inner Z faces (facing under the arch)
            float dInnerPanel = sdBox(vec3(lx, y + 4.10, azPier - 0.54), vec3(1.48, 0.90, 0.08));
            dShaft = max(dShaft, -dInnerPanel);

            // Stepped Plinth Base Moldings around y = -5.15 .. -5.58
            float dPlinth1 = sdRoundBox(vec3(lx, y + 5.20, zPier), vec3(2.06, 0.10, 0.66), 0.018);
            float dPlinth2 = sdRoundBox(vec3(lx, y + 5.38, zPier), vec3(2.16, 0.12, 0.76), 0.020);
            float dPlinth3 = sdRoundBox(vec3(lx, y + 5.54, zPier), vec3(2.24, 0.09, 0.84), 0.016);
            dShaft = min(dShaft, min(dPlinth1, min(dPlinth2, dPlinth3)));

            res = bridgeOpU(res, vec2(dShaft, 1.0));
        }
    }

    // Apply conservative Lipschitz scaling for the sinusoidal bridge curve
    return vec2(res.x * BRIDGE_LIP_SCALE, res.y);
}


// --- PART 6: HERO BOTANICAL FLORA (CYPRESS & HYDRANGEA URN) ---
const float FL_PI  = 3.14159265;
const float FL_TAU = 6.28318530;

const float FL_MAT_MARBLE    = 1.0;
const float FL_MAT_FOLIAGE   = 6.0;
const float FL_MAT_HYDRANGEA = 7.0;

// ----------------------------------------------------------------------------
// Internal helpers (fl_ prefixed)
// ----------------------------------------------------------------------------

mat2 fl_rot2(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, -s, s, c);
}

vec2 fl_minMat(vec2 a, vec2 b) {
    return (a.x < b.x) ? a : b;
}

float fl_smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / max(k, 1e-5);
    return min(a, b) - h * h * k * 0.25;
}

// Smooth C1-continuous asymmetric upward-shingle wave in [0, 1].
// Peaks near the upper end of each cycle and rolls smoothly down (zero step discontinuities -> rock-solid Lipschitz!).
float fl_smoothShingle(float x) {
    float ph = x * FL_TAU;
    float w = 0.5 + 0.5 * sin(ph - 0.55 * sin(ph));
    return pow(clamp(w, 0.0, 1.0), 1.35);
}

// Solid plump pointed hydrangea leaf blade in local space:
// Stem at (0,0,0), grows along +Z to length `len`, half-width `wid`,
// gentle downward arch `arch`, central midrib V-fold, solid thickness `thick`.
float fl_sdLeafBlade(vec3 p, float len, float wid, float arch, float thick) {
    float u = clamp(p.z / max(len, 1e-4), 0.0, 1.0);
    // Arch downward along length and cup gently along midrib
    float yLocal = p.y + arch * u * u - abs(p.x) * 0.18;
    // Pointed broad oval silhouette (vesica-like, full belly, crisp tip)
    float sU = sin(u * FL_PI);
    float halfW = wid * pow(max(sU, 0.0), 0.65) * (1.0 - 0.10 * u);
    // Subtle botanical leaf margin undulation
    halfW += wid * 0.04 * sin(u * 22.0) * sU;

    float d2x = abs(p.x) - halfW;
    float d2z = max(-p.z, p.z - len);
    float d2d = (max(d2x, d2z) < 0.0) ? max(d2x, d2z) : length(max(vec2(d2x, d2z), 0.0));

    // Solid plump 3D extrusion (rock-solid at close-up AND 5m-35m distance)
    vec2 w = vec2(d2d, abs(yLocal) - thick);
    return min(max(w.x, w.y), 0.0) + length(max(w, 0.0)) - 0.0030;
}

// Crisp solid 3-lobed English ivy leaf (Hedera helix) in local space:
// Petiole at (0,0,0), sharp pointed central lobe along +Z of length `sz`,
// two sharp pointed side lobes angled at +/- 58 degrees.
float fl_sdIvyLeaf(vec3 p, float sz) {
    float u = clamp(p.z / max(sz, 1e-4), 0.0, 1.0);
    // Gentle arch along leaf length + central midrib V-crease
    float yLocal = p.y + sz * 0.09 * u * u - abs(p.x) * 0.14;

    // Mirror X for symmetric 3-lobe English ivy silhouette
    vec2 q = vec2(abs(p.x), p.z);

    // Lobe 1: sharp pointed central lobe (broad heart base tapering to crisp point at sz)
    float u1 = clamp(q.y / max(sz, 1e-4), 0.0, 1.0);
    float w1 = sz * 0.34 * pow(max(sin(u1 * FL_PI), 0.0), 0.50) * (1.0 - 0.58 * u1 * u1);
    float d1x = q.x - w1;
    float d1z = max(-q.y, q.y - sz);
    float d1 = (max(d1x, d1z) < 0.0) ? max(d1x, d1z) : length(max(vec2(d1x, d1z), 0.0));

    // Lobe 2: sharp pointed side lobe angled outward at ~58 deg
    vec2 qs = q - vec2(0.02 * sz, 0.15 * sz);
    qs = vec2(qs.x * 0.5299 - qs.y * 0.8480, qs.x * 0.8480 + qs.y * 0.5299);
    float sideLen = sz * 0.72;
    float u2 = clamp(qs.y / max(sideLen, 1e-4), 0.0, 1.0);
    float w2 = sideLen * 0.36 * pow(max(sin(u2 * FL_PI), 0.0), 0.50) * (1.0 - 0.55 * u2 * u2);
    float d2x = abs(qs.x) - w2;
    float d2z = max(-qs.y, qs.y - sideLen);
    float d2 = (max(d2x, d2z) < 0.0) ? max(d2x, d2z) : length(max(vec2(d2x, d2z), 0.0));

    // Crisp union of central + side lobes into unmistakable pointed English ivy silhouette
    float d2d = fl_smin(d1, d2, sz * 0.055);

    // Solid 3D blade thickness (>= 0.010m full thickness for rock-solid mid/far raymarching)
    float thick = max(sz * 0.075, 0.0050);
    vec2 w = vec2(d2d, abs(yLocal) - thick);
    return min(max(w.x, w.y), 0.0) + length(max(w, 0.0)) - 0.0018;
}

// Exact 8-tap 3D cellular floret evaluator on unit sphere direction `n`.
// Guaranteed seam-free across the entire sphere (jitter in [0.24, 0.76] ensures
// 2x2x2 neighborhood around floor(u - 0.5) always contains the exact nearest site).
// Returns crisp, distinct 4-petal hydrangea blossom height in [0.0, 1.1].
float fl_hydrangeaFloretHeight(vec3 n, float freq, float seed) {
    vec3 u = n * freq + vec3(seed * 7.13, seed * 3.71, seed * 5.29);
    vec3 base = floor(u - 0.5);

    float minD2 = 100.0;
    vec3 bestDiff = vec3(0.0);
    vec3 bestCell = vec3(0.0);

    for (int k = 0; k <= 1; k++) {
        for (int j = 0; j <= 1; j++) {
            for (int i = 0; i <= 1; i++) {
                vec3 cell = base + vec3(float(i), float(j), float(k));
                vec3 rnd = hash33(cell);
                vec3 site = cell + 0.24 + 0.52 * rnd;
                vec3 diff = u - site;
                float d2 = dot(diff, diff);
                if (d2 < minD2) {
                    minD2 = d2;
                    bestDiff = diff;
                    bestCell = cell;
                }
            }
        }
    }

    // Project offset vector onto sphere tangent plane at `n`
    vec3 tVec = bestDiff - n * dot(bestDiff, n);

    // Build orthonormal tangent basis on sphere
    vec3 upRef = (abs(n.y) < 0.85) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
    vec3 T = normalize(cross(upRef, n));
    vec3 B = cross(n, T);

    // Local 2D floret coordinates, randomly rotated per floret
    vec2 fuv = vec2(dot(tVec, T), dot(tVec, B));
    float fAng = hash13(bestCell + 19.3) * FL_TAU;
    fuv = fl_rot2(fAng) * fuv;

    float fr = length(fuv);
    float fa = atan(fuv.y, fuv.x);

    // Crisp 4-petal hydrangea cross blossom with rounded overlapping petals & central dimple
    float fourLobe = 0.5 + 0.5 * cos(fa * 4.0);
    float crispPetal = smoothstep(0.14, 0.86, fourLobe);
    float petalEdge = 0.42 + 0.20 * crispPetal;
    float petalMask = 1.0 - smoothstep(petalEdge * 0.42, petalEdge, fr);
    // Flat-topped soft petal dish so individual 4-petal flowers read cleanly
    float pillow = pow(clamp(petalMask, 0.0, 1.0), 0.48);
    float petalRelief = mix(0.62, 1.0, crispPetal);
    float centerDimple = 1.0 - 0.44 * exp(-fr * fr * 70.0);
    float hVar = 0.80 + 0.32 * hash13(bestCell + 41.7);

    return clamp(pillow * petalRelief * centerDimple * hVar, 0.0, 1.12);
}

// ============================================================================
// EXPORT 1: Hero Italian Cypress Tree (Cupressus sempervirens)
// Local space: base of trunk at y = 0.0, razor-sharp feathery apex at y = height.
// ============================================================================
vec2 fl_sdCypress(vec3 p, float height, float maxR, float seed) {
    // 1. Fast conservative bounding-cylinder early exit
    float r = length(p.xz);
    float dyBound = max(max(-p.y, p.y - height - 0.04), 0.0);
    float drBound = max(r - maxR * 1.25, 0.0);
    float dBound = length(vec2(drBound, dyBound));
    if (dBound > 0.18) {
        return vec2(dBound + 0.04, FL_MAT_FOLIAGE);
    }

    // 2. Subtle organic natural curve along trunk
    float hNorm = clamp(p.y / max(height, 0.01), 0.0, 1.0);
    float swayAng = seed * 2.71;
    vec2 lean = vec2(cos(swayAng), sin(swayAng)) * (0.014 * height * hNorm * hNorm);
    vec3 q = p;
    q.xz -= lean;
    r = length(q.xz);

    // 3. Solid tapered woody trunk + spire core (rock-solid at 5m-35m distance!)
    //    Peeks out at bottom (y = 0.0..0.28) and runs all the way into the pointed spire tip.
    float trunkTop = min(0.28, height * 0.18);
    float dCore = sdRoundCone(q, maxR * 0.115, maxR * 0.018, height);
    if (q.y < trunkTop + 0.15) {
        float angT = atan(q.z, q.x);
        float flute = 0.020 * maxR * sin(angT * 3.0 + q.y * 9.0 + seed * 4.0)
                    * (1.0 - smoothstep(0.0, trunkTop + 0.12, q.y));
        dCore = (dCore - flute) * 0.88;
    }

    // 4. Graceful flame/spindle Italian Cypress profile tapering to a razor-sharp spire at y = height
    float skirtY = min(0.14, height * 0.07);
    float spanY = max(height - skirtY, 0.05);
    float t = clamp((q.y - skirtY) / spanY, 0.0, 1.0);

    // Peak fullness around t = 0.28, smooth graceful taper all the way to r = 0 at t = 1.0
    float envR = maxR * 2.86 * pow(max(t, 0.0), 0.50) * pow(max(1.0 - t, 0.0), 1.18);
    // Delicate vertical apical leader tuft at the very top (t = 0.84..1.0)
    float tipNeedle = maxR * 0.060 * smoothstep(0.82, 0.94, t) * (1.0 - t);
    envR += tipNeedle;

    // 5. C1-continuous upward-pointing feathery conifer plumes (zero step artifacts!)
    float ang = atan(q.z, q.x);
    // Steep upward tilt: foliage plumes sweep smoothly upward and slightly outward
    float yTilt = q.y - r * 1.48;
    float invScale = 1.0 / max(maxR, 0.08);

    // Tier A: Primary upward-reaching flame plumes (8 helical columns, smooth C1 shingle wave)
    float vA = yTilt * (2.55 * invScale) + sin(ang * 2.0 + seed * 3.7) * 0.22;
    float uA = ang * 8.0 + yTilt * (2.0 * invScale) + seed * 6.283;
    float vertA = fl_smoothShingle(vA);
    float angA  = pow(0.5 + 0.5 * cos(uA), 1.40);
    float plumeA = vertA * angA;

    // Tier B: Secondary staggered finer upward sprigs (13 helical columns, opposite twist)
    float vB = yTilt * (4.20 * invScale) + 0.47 + cos(ang * 3.0 - seed * 2.1) * 0.25;
    float uB = ang * 13.0 - yTilt * (2.6 * invScale) + seed * 11.3;
    float vertB = fl_smoothShingle(vB);
    float angB  = pow(0.5 + 0.5 * cos(uB), 1.50);
    float plumeB = vertB * angB;

    // Tier C: Fine upward-sweeping feathery conifer needle-spray relief (anisotropic FBM)
    vec3 fCoord = vec3(q.x * 22.0, (q.y - r * 1.30) * 11.0, q.z * 22.0) + vec3(seed * 9.7);
    float microSpray = fbm(fCoord, 3, 2.05, 0.52);
    float fineFrond  = 0.5 + 0.5 * sin(ang * 23.0 + yTilt * (9.5 * invScale) + microSpray * 3.2);

    // Combine multi-scale upward plumes — all scale smoothly with envR so apex stays razor-sharp!
    float plumeLift = plumeA * 0.52 + plumeB * 0.48;
    float dispR = envR * (-0.09 + 0.28 * plumeLift)
                + min(envR * 0.22, 0.036) * (microSpray - 0.46 + 0.26 * (fineFrond - 0.5));

    float effR = max(envR + dispR, 0.0);

    // 6. Exact conical/spindle distance — NEVER clipped flat at top or bottom!
    float dFoliage;
    if (q.y > height) {
        dFoliage = length(vec2(r, q.y - height));
    } else if (q.y < skirtY) {
        dFoliage = length(vec2(max(r - effR, 0.0), skirtY - q.y));
    } else {
        dFoliage = (r - effR) * 0.90;
    }

    // Strict Lipschitz <= 1 scaling (100% speckle-free & rock-solid at close-up AND 5m-35m!)
    dFoliage *= 0.40;

    float dTree = min(dFoliage, dCore);
    return vec2(dTree, FL_MAT_FOLIAGE);
}

// ============================================================================
// EXPORT 2: Hero Hydrangea & Trailing English Ivy Urn
// Local space: bottom of shallow marble urn at y = 0.0, bowl y = 0.0..0.32*scale,
// hydrangea dome y = 0.28..0.88*scale, cascading English ivy primarily toward +X
// (y = 0.34*scale down to -0.85*scale).
// ============================================================================
vec2 fl_sdHydrangeaUrn(vec3 p, float scale, float seed) {
    vec3 q = p / max(scale, 1e-4);

    // 1. Fast conservative bounding-box early exit
    vec3 bCenter = vec3(0.06, 0.04, 0.0);
    vec3 bHalf   = vec3(0.62, 0.98, 0.58);
    float dBox = sdBox(q - bCenter, bHalf);
    if (dBox > 0.16) {
        return vec2((dBox + 0.04) * scale, FL_MAT_MARBLE);
    }

    vec2 res = vec2(1e5, FL_MAT_MARBLE);

    // ------------------------------------------------------------------------
    // A. Shallow Carved Classical Marble Bowl Urn (MAT = 1.0)
    // ------------------------------------------------------------------------
    float dUrnBox = sdBox(q - vec3(0.0, 0.165, 0.0), vec3(0.38, 0.19, 0.38));
    if (dUrnBox < 0.10) {
        float r = length(q.xz);
        float y = q.y;

        float profR;
        if (y < 0.068) {
            // Pedestal foot: flared classical plinth + concave scotia neck
            float ft = clamp(y / 0.068, 0.0, 1.0);
            float plinth = 0.184 - 0.016 * smoothstep(0.0, 0.30, ft);
            float neck   = 0.140 + 0.040 * pow(abs(ft - 0.66) / 0.66, 1.5);
            profR = mix(plinth, neck, smoothstep(0.22, 0.55, ft));
        } else if (y < 0.264) {
            // Wide shallow classical hemispherical bowl belly
            float bt = clamp((y - 0.068) / 0.196, 0.0, 1.0);
            profR = mix(0.146, 0.330, pow(bt, 0.45));
            // Crisp classical fillet bead moulding right under the rim
            profR += 0.011 * exp(-pow((y - 0.250) / 0.009, 2.0));
        } else {
            // Rolled classical lip rim (y = 0.264..0.326)
            float rt = clamp((y - 0.264) / 0.062, 0.0, 1.0);
            float lipBulge = sin(rt * FL_PI);
            profR = 0.334 + 0.026 * lipBulge;
        }

        float dOuter = r - profR;
        float dY = max(-y, y - 0.326);
        float dUrn = (max(dOuter, dY) < 0.0)
            ? max(dOuter, dY)
            : length(max(vec2(dOuter, dY), 0.0));
        dUrn -= 0.005;

        // Carve shallow interior basin above y = 0.24
        float dInner = max(r - 0.288, 0.245 - y);
        dUrn = max(dUrn, -dInner);

        res = fl_minMat(res, vec2(dUrn * 0.80, FL_MAT_MARBLE));
    } else {
        res = fl_minMat(res, vec2(dUrnBox, FL_MAT_MARBLE));
    }

    // ------------------------------------------------------------------------
    // B. 16 Distinct Spherical Hydrangea Flower Heads (MAT = 7.0)
    //    Each globe sculpted with 30-45 plump 4-petal cream-white florets!
    // ------------------------------------------------------------------------
    float dHydBox = sdBox(q - vec3(0.0, 0.58, 0.0), vec3(0.54, 0.38, 0.54));
    if (dHydBox < 0.10) {
        float bestD = 1e5;
        vec3  bestC = vec3(0.0);
        float bestR = 0.10;
        float bestId = 0.0;

        // 16 distinct globes in a lush, full hemispherical mound (zero bare gaps!)
        // 3 crown + 6 mid-upper + 7 lower-outer (including prominent front +X heads)
        for (int i = 0; i < 16; i++) {
            float fi = float(i);
            vec3 j = hash33(vec3(seed * 3.17, fi * 1.37, 2.91)) - 0.5;

            vec3 c;
            float rad;
            if (i < 3) {
                // Top crown tier (3 generous globes)
                float a = fi * 2.0944 + 0.25 + seed * 1.7;
                float ringR = 0.130 + 0.022 * j.x;
                c = vec3(cos(a) * ringR, 0.750 + 0.045 * j.y, sin(a) * ringR);
                rad = 0.128 + 0.016 * j.z;
            } else if (i < 9) {
                // Mid-upper ring (6 lush globes filling the entire mid dome)
                float k = fi - 3.0;
                float a = k * 1.0472 + 0.10 + seed * 2.3;
                float ringR = 0.250 + 0.028 * j.x;
                c = vec3(cos(a) * ringR, 0.585 + 0.048 * j.y, sin(a) * ringR);
                rad = 0.122 + 0.020 * j.z;
            } else {
                // Lower-outer ring (7 varied globes nestled right above rim & ivy)
                float k = fi - 9.0;
                float a = k * 0.8976 + 0.42 + seed * 1.1;
                float ringR = 0.325 + 0.032 * j.x;
                c = vec3(cos(a) * ringR, 0.435 + 0.045 * j.y, sin(a) * ringR);
                rad = 0.105 + 0.022 * j.z;
            }

            c.xz += j.zx * 0.024;

            float dSph = length(q - c) - rad;
            if (dSph < bestD) {
                bestD = dSph;
                bestC = c;
                bestR = rad;
                bestId = fi;
            }
        }

        // Only evaluate high-detail 4-petal floret sculpture near the closest globe!
        float dHyd = bestD;
        if (bestD < 0.040) {
            vec3 v = q - bestC;
            float dist = length(v);
            vec3 n = v / max(dist, 1e-4);

            // Per-globe orientation rotation
            float rotA = hash11(bestId * 7.3 + seed * 5.1) * FL_TAU;
            n.xz = fl_rot2(rotA) * n.xz;
            n.xy = fl_rot2(rotA * 0.63) * n.xy;

            // Crisp, unmistakable 4-petal florets (~28-38 distinct blossoms per globe)
            float freq = mix(2.35, 2.85, clamp((bestR - 0.085) / 0.06, 0.0, 1.0));
            float floretH = fl_hydrangeaFloretHeight(n, freq, seed + bestId * 0.73);

            // Crisp pillowed 4-petal relief (rock-solid Lipschitz!)
            float bumpAmp = 0.0165;
            dHyd = (dist - (bestR - bumpAmp * 0.35 + bumpAmp * floretH)) * 0.65;
        }

        res = fl_minMat(res, vec2(dHyd, FL_MAT_HYDRANGEA));
    } else {
        res = fl_minMat(res, vec2(dHydBox, FL_MAT_HYDRANGEA));
    }

    // ------------------------------------------------------------------------
    // C. Broad Pointed Green Hydrangea Leaves (MAT = 6.0)
    //    Tucked around the urn rim & peeking out between the white globes
    // ------------------------------------------------------------------------
    float dLeafBox = sdBox(q - vec3(0.0, 0.48, 0.0), vec3(0.58, 0.30, 0.58));
    if (dLeafBox < 0.10) {
        float dLeaves = 1e5;

        // 12 bold perimeter hydrangea leaves radiating outward around the urn lip
        float ang = atan(q.z, q.x);
        float sectorN = 12.0;
        float secW = FL_TAU / sectorN;
        float baseIdx = floor((ang + FL_PI) / secW);

        for (int s = 0; s <= 1; s++) {
            float idx = mod(baseIdx + float(s), sectorN);
            float a = (idx + 0.5) * secW - FL_PI;
            vec3 rnd = hash33(vec3(idx * 3.1, seed * 4.7, 8.2));
            a += (rnd.x - 0.5) * 0.22;

            vec3 origin = vec3(cos(a) * 0.275, 0.345 + rnd.y * 0.075, sin(a) * 0.275);
            vec3 lp = q - origin;
            lp.xz = fl_rot2(-a + FL_PI * 0.5) * lp.xz;
            // Pitch leaf gently outward/downward + organic roll
            float pitch = -0.22 + rnd.z * 0.34;
            lp.yz = fl_rot2(pitch) * lp.yz;
            lp.xy = fl_rot2((rnd.x - 0.5) * 0.38) * lp.xy;

            float leafLen = 0.22 + rnd.y * 0.06;
            float leafWid = 0.088 + rnd.z * 0.022;
            float dL = fl_sdLeafBlade(lp, leafLen, leafWid, 0.050, 0.0070);
            dLeaves = min(dLeaves, dL);
        }

        // 8 upper tuck leaves peeking out between the hydrangea globes
        float sectorU = 8.0;
        float secWU = FL_TAU / sectorU;
        float baseU = floor((ang + FL_PI) / secWU);
        for (int s = 0; s <= 1; s++) {
            float idx = mod(baseU + float(s), sectorU);
            float a = (idx + 0.5) * secWU - FL_PI + 0.28 + seed * 0.8;
            vec3 rnd = hash33(vec3(idx * 5.7, seed * 2.3, 14.1));
            vec3 origin = vec3(cos(a) * 0.22, 0.50 + rnd.y * 0.14, sin(a) * 0.22);
            vec3 lp = q - origin;
            lp.xz = fl_rot2(-a + FL_PI * 0.5) * lp.xz;
            lp.yz = fl_rot2(0.06 + rnd.z * 0.28) * lp.yz;
            float dL = fl_sdLeafBlade(lp, 0.18 + rnd.x * 0.04, 0.070, 0.036, 0.0065);
            dLeaves = min(dLeaves, dL);
        }

        // Subtle recessed inner leafy core deep inside the bouquet (never protrudes!)
        float dCore = length((q - vec3(0.0, 0.42, 0.0)) / vec3(0.24, 0.16, 0.24)) * 0.16 - 0.16;
        dLeaves = min(dLeaves, dCore);

        res = fl_minMat(res, vec2(dLeaves * 0.80, FL_MAT_FOLIAGE));
    } else {
        res = fl_minMat(res, vec2(dLeafBox, FL_MAT_FOLIAGE));
    }

    // ------------------------------------------------------------------------
    // D. Graceful Cascading English Ivy Vines draping down +X face (MAT = 6.0)
    //    4 slender curving stems + lush alternating 3-lobed ivy leaves
    //    Conservative bounding box guarantees ZERO ray-skipping at any angle!
    // ------------------------------------------------------------------------
    float dIvyBox = sdBox(q - vec3(0.36, -0.24, 0.0), vec3(0.28, 0.72, 0.46));
    if (dIvyBox < 0.10) {
        float dIvy = 1e5;

        for (int v = 0; v < 4; v++) {
            float fv = float(v);
            vec3 vr = hash33(vec3(fv * 4.3, seed * 6.1, 1.9)) - 0.5;

            // 4 natural cascading vines across the +X front rim of the urn
            float zBase, vineLen, xOut;
            if (v == 0) {
                // Hero long cascading vine (center-right)
                zBase = 0.095 + vr.x * 0.03;
                vineLen = 1.16 + vr.y * 0.08;
                xOut = 0.395;
            } else if (v == 1) {
                // Medium-long cascade (center-left)
                zBase = -0.115 + vr.x * 0.03;
                vineLen = 0.88 + vr.y * 0.07;
                xOut = 0.375;
            } else if (v == 2) {
                // Lush secondary cascade beside hero vine
                zBase = 0.195 + vr.x * 0.03;
                vineLen = 0.94 + vr.y * 0.07;
                xOut = 0.360;
            } else {
                // Shorter accent vine on outer left edge
                zBase = -0.245 + vr.x * 0.03;
                vineLen = 0.64 + vr.y * 0.06;
                xOut = 0.335;
            }

            float yTop = 0.32;
            float yBot = yTop - vineLen;

            // Graceful hanging vine centerline (cx(y), y, cz(y))
            // Emerges naturally from tucked inside the rim (x=0.22) and arches over the lip!
            float yc = clamp(q.y, yBot, yTop);
            float drop = yTop - yc;
            float tDrop = drop / max(vineLen, 0.01);

            float archOut = smoothstep(0.0, 0.14, drop);
            float cx = mix(0.22, xOut, archOut)
                     + 0.024 * sin(drop * 5.6 + fv * 2.1 + seed * 3.0) * smoothstep(0.05, 0.30, drop);
            float cz = zBase
                     + 0.036 * sin(drop * 4.4 + fv * 1.7 - seed * 2.3) * smoothstep(0.05, 0.35, drop);

            // Solid slender stem SDF (>= 0.010m radius for rock-solid mid/far raymarching)
            float stemR = mix(0.0120, 0.0085, tDrop);
            float dyStem = max(yBot - q.y, q.y - yTop);
            float dStem = length(vec3(q.x - cx, max(dyStem, 0.0), q.z - cz)) - stemR;
            dIvy = min(dIvy, dStem);

            // Alternating crisp pointed 3-lobed English ivy leaves along the vine
            float stepY = 0.080;
            float maxLeafIdx = floor((vineLen - 0.02) / stepY);
            float rawIdx = floor((yTop - q.y) / stepY);

            // Evaluate 3 adjacent leaf cells (k = -1, 0, 1) so larger lush leaves NEVER clip!
            for (int k = -1; k <= 1; k++) {
                float lid = clamp(rawIdx + float(k), 0.0, maxLeafIdx);
                float lDrop = (lid + 0.48) * stepY;
                float ly = yTop - lDrop;
                float lt = clamp(lDrop / max(vineLen, 0.01), 0.0, 1.0);

                float lArch = smoothstep(0.0, 0.14, lDrop);
                float lx = mix(0.22, xOut, lArch)
                         + 0.024 * sin(lDrop * 5.6 + fv * 2.1 + seed * 3.0) * smoothstep(0.05, 0.30, lDrop);
                float lz = zBase
                         + 0.036 * sin(lDrop * 4.4 + fv * 1.7 - seed * 2.3) * smoothstep(0.05, 0.35, lDrop);

                float side = (mod(lid, 2.0) < 0.5) ? -1.0 : 1.0;
                vec3 lr = hash33(vec3(lid * 3.7, fv * 7.1, seed * 5.3)) - 0.5;

                // Bold, unmistakable pointed 3-lobed English ivy leaves shrinking toward hanging tip
                float leafSz = mix(0.142, 0.054, pow(lt, 0.80)) * (0.88 + 0.24 * lr.x);

                // Petiole offsets gracefully alternating left/right so leaves drape naturally!
                vec3 leafOrg = vec3(lx + 0.014, ly, lz + side * (0.012 + leafSz * 0.18));
                vec3 lp = q - leafOrg;

                // Map world -> leaf local space:
                // local +Z = leaf tip (pointing downward -Y), local +Y = leaf face normal (+X), local +X = leaf width (+/-Z)
                vec3 loc = vec3(lp.z, lp.x, -lp.y);
                // Splay alternating left/right along the vine
                loc.xz = fl_rot2(side * (0.58 + 0.24 * lr.y)) * loc.xz;
                // Tilt face gracefully outward toward +X so sharp 3-lobe silhouette reads clearly!
                loc.yz = fl_rot2(0.26 + 0.24 * lr.z) * loc.yz;
                // Subtle natural roll
                loc.xy = fl_rot2(side * 0.24 + 0.28 * lr.x) * loc.xy;

                float dL = fl_sdIvyLeaf(loc, leafSz);
                dIvy = min(dIvy, dL);
            }
        }

        res = fl_minMat(res, vec2(dIvy * 0.78, FL_MAT_FOLIAGE));
    } else {
        res = fl_minMat(res, vec2(dIvyBox, FL_MAT_FOLIAGE));
    }

    return vec2(res.x * scale, res.y);
}


// --- PART 3: 100x GRAND GOTHIC-BAROQUE CATHEDRAL PALACE ---
const float PALACE_BAY = 6.0;
const float PALACE_CROSSING_PERIOD = 24.0;

const float MAT_PAL_MARBLE  = 1.0;
const float MAT_PAL_GOLD    = 2.0;
const float MAT_PAL_WINDOW  = 4.0;
const float MAT_PAL_ROOFGL  = 5.0;
const float MAT_PAL_CYPRESS = 6.0;
const float MAT_PAL_FLOWERS = 7.0;

// ----------------------------------------------------------------------------
// Helper operators & architectural/botanical primitives (prefixed pal_)
// ----------------------------------------------------------------------------

vec2 pal_min(vec2 a, vec2 b) {
    return (a.x < b.x) ? a : b;
}

// Exact-Lipschitz 2D pointed Gothic arch centered at x = 0.
// Straight sides below y = springY down to y = baseY, pointed ogive apex at y = springY + archH.
float pal_sdPointedArch2D(vec2 p, float halfW, float baseY, float springY, float archH) {
    float ah = max(archH, halfW + 0.05);
    float cx = (ah * ah - halfW * halfW) / (2.0 * halfW);
    float r = cx + halfW;
    vec2 q = vec2(abs(p.x) + cx, max(0.0, p.y - springY));
    float dArch = length(q) - r;
    return max(dArch, baseY - p.y);
}

// Exact-Lipschitz 2D Gothic quatrefoil / multi-foil rosette ring (n lobes)
float pal_sdFoil2D(vec2 p, float rRing, float rLobe, float nLobes, float thick) {
    vec2 pol = domPolar(p, nLobes);
    float dLobes = abs(length(pol - vec2(rRing * 0.56, 0.0)) - rLobe) - thick;
    float dOuter = abs(length(p) - rRing) - thick;
    return min(dOuter, dLobes);
}

// Continuous, exact-Lipschitz BCC 3D sphere lattice for dense sculpted flower heads / foliage clusters.
// Two interleaved 3D grids offset by half-cell eliminate cell-boundary seams completely.
float pal_sdBccSpheres(vec3 q, float cell, float rad) {
    float h = cell * 0.5;
    vec3 a = mod(q + h, cell) - h;
    vec3 b = mod(q, cell) - h;
    float dA = length(a) - rad;
    float dB = length(b) - rad * 0.94;
    return min(dA, dB);
}

// Exact-Lipschitz 3D Gothic pinnacle spirelet with carved golden crocket buds
vec2 pal_sdPinnacle(vec3 p, float w, float h) {
    float b = sdBox(p - vec3(0.0, (h + w) * 0.5, 0.0), vec3(w * 1.55, (h + w) * 0.58, w * 1.55));
    if (b > 0.35) return vec2(b, MAT_PAL_MARBLE);

    float shaftH = h * 0.36;
    float dShaft = sdBox(p - vec3(0.0, shaftH * 0.5, 0.0), vec3(w, shaftH * 0.5, w));
    // Recessed Gothic niche panels on the pinnacle shaft faces
    float dNiche = min(
        sdBox(p - vec3(0.0, shaftH * 0.48, 0.0), vec3(w * 1.05, shaftH * 0.34, w * 0.44)),
        sdBox(p - vec3(0.0, shaftH * 0.48, 0.0), vec3(w * 0.44, shaftH * 0.34, w * 1.05))
    );
    dShaft = opSubtract(dShaft, max(dNiche, -(max(abs(p.x), abs(p.z)) - w * 0.84)));

    float dCollar = sdBox(p - vec3(0.0, shaftH, 0.0), vec3(w * 1.20, 0.085, w * 1.20));

    float spireH = h * 0.64;
    vec3 sp = p - vec3(0.0, shaftH + spireH * 0.5, 0.0);
    float dSpire = sdCappedCone(sp, spireH * 0.5, w * 0.90, 0.024);

    float dMarble = min(min(dShaft, dCollar), dSpire);

    // Gold cornice collar + finial orb & slender Gothic cross at top
    vec3 gp = p - vec3(0.0, h, 0.0);
    float dFinial = sdSphere(gp, w * 0.21);
    float dCrossV = sdBox(gp - vec3(0.0, w * 0.50, 0.0), vec3(0.032, w * 0.46, 0.032));
    float dCrossH = sdBox(gp - vec3(0.0, w * 0.62, 0.0), vec3(w * 0.32, 0.032, 0.032));
    float dBand = sdBox(p - vec3(0.0, shaftH + 0.055, 0.0), vec3(w * 1.25, 0.042, w * 1.25));
    float dGold = min(min(dFinial, dBand), min(dCrossV, dCrossH));

    // Gold corner ribs studded with carved Gothic crocket leaf-buds along spire edges
    float t = clamp((p.y - shaftH) / max(spireH, 0.01), 0.0, 1.0);
    float rad = mix(w * 0.90, 0.032, t);
    vec2 ap = abs(p.xz);
    float crocketPulse = 0.5 + 0.5 * sin(p.y * 15.0);
    float ribR = 0.036 + 0.028 * crocketPulse * (1.0 - t * 0.55);
    float dRidge = length(ap - vec2(rad * 0.70)) - ribR;
    dRidge = max(dRidge, abs(p.y - (shaftH + spireH * 0.5)) - spireH * 0.48);
    dGold = min(dGold, dRidge * 0.85);

    return pal_min(vec2(dMarble, MAT_PAL_MARBLE), vec2(dGold, MAT_PAL_GOLD));
}

// ----------------------------------------------------------------------------
// 1. Monumental Terrace, Blind-Arch Frieze, Balustrade & Substructure Arches
// ----------------------------------------------------------------------------
vec2 pal_sdTerrace(vec3 lp, float zBay, float zHalf, vec2 curBest) {
    vec2 res = curBest;

    // Main terrace deck slab (lx = -5.6 to -2.98, y = -0.35 to 0.20)
    float dDeck = sdBox(vec3(lp.x + 4.29, lp.y + 0.075, 0.0), vec3(1.31, 0.275, 1.0));
    float dCorniceTop = sdBox(vec3(lp.x + 2.93, lp.y - 0.14, 0.0), vec3(0.16, 0.088, 1.0));
    float dCorniceSub = sdBox(vec3(lp.x + 2.98, lp.y - 0.02, 0.0), vec3(0.11, 0.055, 1.0));
    float dCorniceBot = sdBox(vec3(lp.x + 2.95, lp.y + 1.18, 0.0), vec3(0.15, 0.095, 1.0));

    // Frieze wall with deep recessed Gothic blind-arch panels (y = -1.15 to 0.10)
    float dFrieze = sdBox(vec3(lp.x + 4.30, lp.y + 0.525, 0.0), vec3(1.30, 0.625, 1.0));
    float dBlind2D = pal_sdPointedArch2D(vec2(zHalf, lp.y), 1.04, -1.04, -0.60, 0.62);
    float dBlindCut = max(dBlind2D, abs(lp.x + 2.98) - 0.20);
    dFrieze = opSubtract(dFrieze, dBlindCut);

    // Recessed inner molded arch frame inside the blind panel
    float dBlindIn2D = pal_sdPointedArch2D(vec2(zHalf, lp.y), 0.86, -0.96, -0.60, 0.48);
    float dBlindStep = max(max(dBlind2D, -dBlindIn2D), abs(lp.x + 3.07) - 0.06);

    // Fluted frieze pilasters at zHalf = +-1.5
    float zPil = abs(zHalf) - 1.5;
    float dPil = sdBox(vec3(lp.x + 3.00, lp.y + 0.52, zPil), vec3(0.16, 0.72, 0.22));
    float dPilCap = sdBox(vec3(lp.x + 2.97, lp.y - 0.02, zPil), vec3(0.20, 0.075, 0.26));

    float dMarble = min(min(dDeck, min(dFrieze, dBlindStep)), min(min(dCorniceTop, dCorniceSub), min(dCorniceBot, min(dPil, dPilCap))));

    // Gold cornice fillets + blind-arch gold outline + carved Gothic quatrefoil medallion!
    float dGoldCornice = sdBox(vec3(lp.x + 2.80, lp.y - 0.16, 0.0), vec3(0.032, 0.030, 1.0));
    float dGoldFrieze = sdBox(vec3(lp.x + 2.84, lp.y + 1.16, 0.0), vec3(0.032, 0.030, 1.0));
    float dBlindGold = max(abs(dBlind2D + 0.03) - 0.032, abs(lp.x + 3.03) - 0.055);
    // Carved golden Gothic quatrefoil rosette + central boss inside each blind-arch panel
    vec2 qfP = vec2(zHalf, lp.y + 0.55);
    float dQuat2D = pal_sdFoil2D(qfP, 0.28, 0.125, 4.0, 0.028);
    float dBoss = length(qfP) - 0.065;
    float dMedallion = max(min(dQuat2D, dBoss), abs(lp.x + 3.12) - 0.055);
    // Flanking small gold fleur-de-lis spandrel buds inside blind arch
    vec2 spP = vec2(abs(zHalf) - 0.54, lp.y + 0.74);
    float dSpBud = max(length(spP) - 0.075, abs(lp.x + 3.12) - 0.048);

    float dGold = min(min(dGoldCornice, dGoldFrieze), min(dBlindGold, min(dMedallion, dSpBud)));

    res = pal_min(res, vec2(dMarble, MAT_PAL_MARBLE));
    res = pal_min(res, vec2(dGold, MAT_PAL_GOLD));

    // Carved Marble Balustrade (y = 0.20 to 1.55, lx = -3.02)
    float bBal = sdBox(vec3(lp.x + 3.02, lp.y - 0.88, 0.0), vec3(0.38, 0.78, 1.0));
    if (bBal < res.x) {
        float dRailBot = sdBox(vec3(lp.x + 3.02, lp.y - 0.26, 0.0), vec3(0.16, 0.06, 1.0));
        float dRailTop = sdBox(vec3(lp.x + 3.02, lp.y - 1.10, 0.0), vec3(0.19, 0.068, 1.0));
        float dPost = sdBox(vec3(lp.x + 3.02, lp.y - 0.68, zPil), vec3(0.22, 0.50, 0.24));

        // Classical carved marble urn planter on top of each pier
        vec3 up = vec3(lp.x + 3.02, lp.y - 1.32, zPil);
        float dUrn = sdCappedCone(up, 0.16, 0.11, 0.26);
        dUrn = min(dUrn, sdBox(up + vec3(0.0, 0.14, 0.0), vec3(0.16, 0.045, 0.16)));
        dUrn = min(dUrn, sdCylinder(up - vec3(0.0, 0.16, 0.0), 0.032, 0.28));

        // Turned stone balusters repeating every 0.34m along Z
        float zBal = domRepeat(zHalf, 0.34);
        float by = lp.y - 0.68;
        float belly = 0.048 + 0.024 * cos(clamp(by, -0.38, 0.38) * 7.8);
        float dBals = sdCylinder(vec3(lp.x + 3.02, by, zBal), 0.38, belly);
        dBals = max(dBals, abs(zHalf) - 1.24);

        float dBalM = min(min(dRailBot, dRailTop), min(min(dPost, dUrn), dBals));
        float dGoldRail = sdBox(vec3(lp.x + 2.85, lp.y - 1.10, 0.0), vec3(0.028, 0.024, 1.0));
        float dGoldUrn = sdCylinder(up - vec3(0.0, 0.16, 0.0), 0.018, 0.295);

        res = pal_min(res, vec2(dBalM, MAT_PAL_MARBLE));
        res = pal_min(res, vec2(min(dGoldRail, dGoldUrn), MAT_PAL_GOLD));
    }

    // Monumental Substructure Pointed Gothic Arches descending into clouds (y = -1.2 to -14.0)
    float bSub = sdBox(vec3(lp.x + 4.30, lp.y + 7.60, 0.0), vec3(1.55, 6.50, 1.0));
    if (bSub < res.x) {
        float dSubWall = sdBox(vec3(lp.x + 4.30, lp.y + 7.60, 0.0), vec3(1.30, 6.40, 1.0));
        float dSubArch2D = pal_sdPointedArch2D(vec2(zHalf, lp.y), 1.12, -14.5, -4.2, 2.35);
        float dSubCut = max(dSubArch2D, abs(lp.x + 4.30) - 1.45);
        dSubWall = opSubtract(dSubWall, dSubCut);
        float dSubPier = sdBox(vec3(lp.x + 3.04, lp.y + 7.60, zPil), vec3(0.24, 6.40, 0.28));
        float dSubGold = max(abs(dSubArch2D) - 0.045, abs(lp.x + 2.98) - 0.06);

        res = pal_min(res, vec2(min(dSubWall, dSubPier), MAT_PAL_MARBLE));
        res = pal_min(res, vec2(dSubGold, MAT_PAL_GOLD));
    }

    return res;
}

// ----------------------------------------------------------------------------
// 2. Sculpted Italian Cypress Trees (MAT 6), Lush Dark-Green Foliage Beds &
//    Trailing Ivy Vines (MAT 6) Studded with Individual White Roses (MAT 7)
// ----------------------------------------------------------------------------
vec2 pal_sdVegetation(vec3 lp, float zBay, float zHalf, float bayId, vec2 curBest) {
    vec2 res = curBest;

    // --- A. Hero Feathery Pointed Italian Cypresses (16 unique periodic trees per 48m loop!) ---
    float side = (zBay >= 0.0) ? 1.0 : -1.0;
    float treeId = mod(bayId * 2.0 + (side > 0.0 ? 1.0 : 0.0), 16.0);
    vec4 rt1 = hash44(vec4(treeId, 11.0, 29.0, 7.0));
    vec4 rt2 = hash44(vec4(treeId, 53.0, 19.0, 41.0));

    float zCyp = abs(zBay) - (1.84 + (rt1.x - 0.5) * 0.52);
    float xCyp = lp.x + 3.74 + (rt1.y - 0.5) * 0.30;
    float cypH = mix(2.35, 4.90, pow(rt1.z, 0.85));
    float cypR = mix(0.32, 0.54, rt1.w);
    vec3 cp = vec3(xCyp, lp.y - 0.22, zCyp);

    float bCyp = sdBox(cp - vec3(0.0, cypH * 0.52, 0.0), vec3(cypR + 0.35, cypH * 0.56, cypR + 0.35));
    if (bCyp < res.x) {
        cp.xz = rot2(rt2.x * TAU) * cp.xz;
        vec2 dCyp = fl_sdCypress(cp, cypH, cypR, treeId * 1.37 + 0.5);
        res = pal_min(res, dCyp);
    }

    // --- B. Hero Hydrangea & Cascading English Ivy Urns (16 unique periodic urns per 48m loop!) ---
    float zFlw = abs(zHalf) - 1.5;
    float pierId = domRepeatId(lp.z + 1.5, PALACE_BAY * 0.5);
    float pId = mod(pierId, 16.0);
    vec4 rf1 = hash44(vec4(pId, 37.0, 13.0, 5.0));

    float urnScale = mix(0.84, 1.24, rf1.x);
    // Seated cleanly atop the marble balustrade pier cap (y = 1.10), +X ivy draping over the front!
    vec3 up = vec3(lp.x + 2.94, lp.y - 1.10, zFlw + (rf1.y - 0.5) * 0.08);
    float bUrn = sdBox(up - vec3(0.06, 0.05, 0.0), vec3(0.75, 1.35, 0.75) * urnScale);
    if (bUrn < res.x) {
        // Gentle natural yaw variation while keeping cascading ivy facing the bridge (+X)
        up.xz = rot2((rf1.z - 0.5) * 0.42) * up.xz;
        vec2 dUrn = fl_sdHydrangeaUrn(up, urnScale, pId * 2.13 + 1.0);
        res = pal_min(res, dUrn);
    }

    return res;
}

//    (lx = -5.4 to -7.1, y = 0.2..6.85)
// ----------------------------------------------------------------------------
vec2 pal_sdLowerArcade(vec3 lp, float zBay) {
    // Deep arcade wall mass (lx = -5.40 to -7.15) for real 1.65m recessed interior shadows
    float dWall = sdBox(vec3(lp.x + 6.28, lp.y - 3.20, 0.0), vec3(0.88, 3.00, 1.0));

    // Order 1 (outermost) pointed Gothic arch opening
    float dArch1 = pal_sdPointedArch2D(vec2(zBay, lp.y), 1.96, 0.15, 3.10, 2.35);
    float dCut1 = max(dArch1, abs(lp.x + 5.75) - 0.45);
    dWall = opSubtract(dWall, dCut1);

    // Order 2 (mid stepped archivolt)
    float dArch2 = pal_sdPointedArch2D(vec2(zBay, lp.y), 1.76, 0.15, 3.10, 2.15);
    float dCut2 = max(dArch2, abs(lp.x + 6.25) - 0.55);
    dWall = opSubtract(dWall, dCut2);

    // Order 3 (deepest inner arch reveal right in front of the tracery plane)
    float dArch3 = pal_sdPointedArch2D(vec2(zBay, lp.y), 1.60, 0.15, 3.10, 1.98);
    float dCut3 = max(dArch3, abs(lp.x + 6.72) - 0.45);
    dWall = opSubtract(dWall, dCut3);

    // Outer projecting fluted buttress piers at bay boundaries (zBay = +-3.0)
    float zPier = abs(zBay) - 3.0;
    float dPier = sdBox(vec3(lp.x + 5.15, lp.y - 3.25, zPier), vec3(0.46, 3.05, 0.48));
    float dPierBase = sdBox(vec3(lp.x + 5.10, lp.y - 0.48, zPier), vec3(0.54, 0.28, 0.56));
    float flute = 0.015 * sin(lp.z * 26.0);
    dPier += flute * smoothstep(-5.0, -4.65, lp.x);

    // Upper gallery cornice & Gothic parapet balustrade at y = 6.0..6.78
    float dCornice = sdBox(vec3(lp.x + 5.75, lp.y - 6.18, 0.0), vec3(0.85, 0.20, 1.0));
    float dGalleryRail = sdBox(vec3(lp.x + 5.08, lp.y - 6.68, 0.0), vec3(0.14, 0.075, 1.0));
    float zGBal = domRepeat(zBay, 0.36);
    float dGBal = sdCylinder(vec3(lp.x + 5.08, lp.y - 6.45, zGBal), 0.19, 0.044);

    // --- REAL 3D CARVED GOTHIC TRACERY FILLING EVERY LOWER ARCADE ARCH (lx = -6.72) ---
    // 3 slender vertical lancet mullions at zBay = 0.0, +-0.80 dividing into 4 tall lancets
    float zMul3 = min(abs(zBay), abs(abs(zBay) - 0.80));
    float dMul = sdBox(vec3(lp.x + 6.72, lp.y - 1.95, zMul3), vec3(0.085, 1.85, 0.048));
    // Central thicker king-mullion rising higher to support the upper rose tracery
    float dKingMul = sdBox(vec3(lp.x + 6.70, lp.y - 2.15, zBay), vec3(0.10, 2.00, 0.062));
    // Horizontal stone transom bar at y = 2.15
    float dTransom = sdBox(vec3(lp.x + 6.74, lp.y - 2.15, zBay), vec3(0.065, 0.055, 1.65));

    // 4 pointed Gothic sub-arch heads crowning the 4 lancets (centered at zBay = +-0.40, +-1.20)
    float zSubC = abs(abs(zBay) - 0.80) - 0.40;
    float dSubArch2D = pal_sdPointedArch2D(vec2(zSubC, lp.y), 0.36, 0.15, 3.15, 0.62);
    float dSubArchBar = max(abs(dSubArch2D) - 0.045, max(3.05 - lp.y, abs(lp.x + 6.72) - 0.08));

    // 2 mid-level twin pointed arches grouping pairs of lancets (centered at zBay = +-0.80)
    float dTwinArch2D = pal_sdPointedArch2D(vec2(abs(zBay) - 0.80, lp.y), 0.76, 0.15, 3.25, 1.02);
    float dTwinBar = max(abs(dTwinArch2D) - 0.052, max(3.20 - lp.y, abs(lp.x + 6.70) - 0.09));

    float dTraceryMarble = min(min(dMul, dKingMul), min(dTransom, min(dSubArchBar, dTwinBar)));
    dTraceryMarble = max(dTraceryMarble, dArch3 + 0.01);

    float dMarble = min(min(dWall, min(dPier, dPierBase)), min(min(dCornice, dGalleryRail), min(dGBal, dTraceryMarble)));

    // --- GOLD ARCHIVOLT FILLETS & BAR TRACERY ROSETTES ---
    float dGoldArch1 = max(abs(dArch1) - 0.048, abs(lp.x + 5.36) - 0.07);
    float dGoldArch2 = max(abs(dArch2) - 0.038, abs(lp.x + 5.96) - 0.06);
    float dGoldCap = sdBox(vec3(lp.x + 5.12, lp.y - 5.95, zPier), vec3(0.52, 0.09, 0.54));
    float dGoldFrieze = sdBox(vec3(lp.x + 4.92, lp.y - 6.20, 0.0), vec3(0.045, 0.05, 1.0));

    // Central Gothic 6-foil tracery rosette in the upper arch head (zBay = 0, y = 4.38)
    vec2 rHead = vec2(zBay, lp.y - 4.38);
    float dHeadRose = pal_sdFoil2D(rHead, 0.54, 0.21, 6.0, 0.042);
    // Two flanking golden trefoil rings tucked in the sub-arch spandrels (zBay = +-0.80, y = 3.78)
    vec2 rSide = vec2(abs(zBay) - 0.80, lp.y - 3.78);
    float dSideFoil = pal_sdFoil2D(rSide, 0.26, 0.108, 3.0, 0.032);
    // Gold vertical fillet highlights on the lancet mullions
    float dGoldMul = max(sdBox(vec3(lp.x + 6.64, lp.y - 1.95, zMul3), vec3(0.035, 1.85, 0.028)), dArch3 + 0.02);
    float dGoldTracery = max(min(dHeadRose, dSideFoil), abs(lp.x + 6.68) - 0.088);
    dGoldTracery = max(dGoldTracery, dArch3 + 0.02);

    float dGold = min(min(dGoldArch1, dGoldArch2), min(min(dGoldCap, dGoldFrieze), min(dGoldTracery, dGoldMul)));

    // Deeply recessed warm glowing cathedral window interior backing (lx = -7.05)
    float dWin = sdBox(vec3(lp.x + 7.05, lp.y - 2.85, zBay), vec3(0.08, 2.65, 1.98));
    dWin = max(dWin, dArch2 + 0.01);

    // Lush dark-green foliage & tiny white blossom accents peeking over the upper gallery balustrade (y = 6.55..7.05)
    float dGalEnv = sdBox(vec3(lp.x + 5.36, lp.y - 6.76, 0.0), vec3(0.24, 0.22, 1.0));
    dGalEnv = max(dGalEnv, abs(zBay) - 2.35);
    float dGalHedge = max(dGalEnv, pal_sdBccSpheres(lp, 0.19, 0.092));
    float dGalFlw = max(dGalEnv - 0.02, pal_sdBccSpheres(lp + vec3(0.05, -0.04, 0.08), 0.34, 0.068));
    dGalFlw = max(dGalFlw, 6.76 - lp.y);

    vec2 res = pal_min(vec2(dMarble, MAT_PAL_MARBLE), vec2(dGold, MAT_PAL_GOLD));
    res = pal_min(res, vec2(dWin, MAT_PAL_WINDOW));
    res = pal_min(res, vec2(dGalHedge * 0.78, MAT_PAL_CYPRESS));
    res = pal_min(res, vec2(dGalFlw * 0.78, MAT_PAL_FLOWERS));
    return res;
}

// ----------------------------------------------------------------------------
// 4. Flying Buttresses (with Crockets), Pinnacles & Clerestory Rose Windows
// ----------------------------------------------------------------------------
vec2 pal_sdClerestoryAndButtresses(vec3 lp, float zBay, vec2 curBest) {
    vec2 res = curBest;
    float zPier = abs(zBay) - 3.0;

    // --- A. Upper Clerestory Nave Wall & Ornate Rose Windows (lx = -8.2 to -9.2, y = 6.2 to 15.6) ---
    float bWall = sdBox(vec3(lp.x + 8.55, lp.y - 10.80, 0.0), vec3(1.10, 4.95, 1.0));
    if (bWall < res.x) {
        float dWall = sdBox(vec3(lp.x + 8.72, lp.y - 9.30, 0.0), vec3(0.55, 3.10, 1.0));
        // Stepped 2-order Gothic window recess
        float dWin1 = pal_sdPointedArch2D(vec2(zBay, lp.y), 1.86, 6.45, 9.00, 2.58);
        float dWin2 = pal_sdPointedArch2D(vec2(zBay, lp.y), 1.66, 6.45, 9.00, 2.36);
        dWall = opSubtract(dWall, max(dWin1, abs(lp.x + 8.38) - 0.30));
        dWall = opSubtract(dWall, max(dWin2, abs(lp.x + 8.85) - 0.48));

        float dCPier = sdBox(vec3(lp.x + 8.15, lp.y - 9.35, zPier), vec3(0.38, 3.15, 0.40));
        float dCCornice = sdBox(vec3(lp.x + 8.35, lp.y - 12.25, 0.0), vec3(0.58, 0.22, 1.0));

        // Carved marble lancet mullions & pointed sub-arches below the rose window
        float zCMul = min(abs(zBay), abs(abs(zBay) - 0.76));
        float dCMul = sdBox(vec3(lp.x + 8.76, lp.y - 7.55, zCMul), vec3(0.075, 1.15, 0.048));
        float zCSub = abs(abs(zBay) - 0.76) - 0.38;
        float dCSub2D = pal_sdPointedArch2D(vec2(zCSub, lp.y), 0.35, 6.45, 8.05, 0.56);
        float dCSub = max(abs(dCSub2D) - 0.042, max(7.95 - lp.y, abs(lp.x + 8.76) - 0.075));
        float dCTracM = max(min(dCMul, dCSub), dWin2 + 0.02);

        float dMarble = min(min(dWall, dCTracM), min(dCPier, dCCornice));

        // Ornate Golden Rose Window Tracery at (zBay = 0, y = 9.75, lx = -8.72)
        vec2 rp = vec2(zBay, lp.y - 9.75);
        float rDist = length(rp);
        float dRoseOuter = abs(rDist - 1.14) - 0.062;
        float dRoseMid = abs(rDist - 0.64) - 0.036;
        float dRoseInner = abs(rDist - 0.32) - 0.036;
        vec2 rPol = domPolar(rp, 12.0);
        float dSpokes = max(abs(rPol.y) - 0.028, rDist - 1.14);
        float dPetals = abs(length(rPol - vec2(0.88, 0.0)) - 0.165) - 0.028;
        float dRose2D = min(min(dRoseOuter, min(dRoseMid, dRoseInner)), min(dSpokes, dPetals));
        // Flanking golden trefoil spandrel rings below the rose (zBay = +-1.08, y = 8.78)
        float dSpRing = pal_sdFoil2D(vec2(abs(zBay) - 1.08, lp.y - 8.78), 0.24, 0.095, 3.0, 0.026);
        float dRose = max(min(dRose2D, dSpRing), abs(lp.x + 8.72) - 0.085);

        // Gold mullion fillets + stepped arch rim trims + top cornice gold band
        float dMullGold = max(sdBox(vec3(lp.x + 8.68, lp.y - 7.55, zCMul), vec3(0.035, 1.15, 0.026)), dWin2 + 0.02);
        float dWinRim1 = max(abs(dWin1) - 0.050, abs(lp.x + 8.16) - 0.07);
        float dWinRim2 = max(abs(dWin2) - 0.038, abs(lp.x + 8.58) - 0.06);
        float dTopGold = sdBox(vec3(lp.x + 7.82, lp.y - 12.30, 0.0), vec3(0.05, 0.06, 1.0));
        float dGold = min(min(dRose, dMullGold), min(min(dWinRim1, dWinRim2), dTopGold));

        // Deeply recessed warm glowing stained glass backing (lx = -9.12)
        float dGlass = sdBox(vec3(lp.x + 9.12, lp.y - 9.00, zBay), vec3(0.08, 2.75, 1.88));
        dGlass = max(dGlass, dWin1 + 0.02);

        res = pal_min(res, vec2(dMarble, MAT_PAL_MARBLE));
        res = pal_min(res, vec2(dGold, MAT_PAL_GOLD));
        res = pal_min(res, vec2(dGlass, MAT_PAL_WINDOW));

        // Upper clerestory pier pinnacle spires (y = 12.35..15.3)
        vec3 upP = vec3(lp.x + 8.12, lp.y - 12.35, zPier);
        float bUpPin = sdBox(upP - vec3(0.0, 1.50, 0.0), vec3(0.62, 1.75, 0.62));
        if (bUpPin < res.x) {
            res = pal_min(res, pal_sdPinnacle(upP, 0.34, 2.75));
        }
    }

    // --- B. Outer Buttress Piers, Pinnacles & Soaring Flying Buttress Arches with Crockets ---
    float bFly = sdBox(vec3(lp.x + 6.55, lp.y - 9.20, zPier), vec3(2.20, 3.30, 0.68));
    if (bFly < res.x) {
        // Outer pier rising from y = 6.2 to 8.45 at lx = -5.05
        float dOutPier = sdBox(vec3(lp.x + 5.05, lp.y - 7.35, zPier), vec3(0.42, 1.15, 0.42));
        res = pal_min(res, vec2(dOutPier, MAT_PAL_MARBLE));

        // Gothic pinnacle atop the outer buttress pier (y = 8.45..11.2)
        vec3 op = vec3(lp.x + 5.05, lp.y - 8.45, zPier);
        float bOutPin = sdBox(op - vec3(0.0, 1.45, 0.0), vec3(0.62, 1.70, 0.62));
        if (bOutPin < res.x) {
            res = pal_min(res, pal_sdPinnacle(op, 0.36, 2.60));
        }

        // Soaring curved Flying Buttress Arch sweeping from (-5.05, 7.65) up to (-8.22, 11.75)
        vec2 fp = vec2(lp.x, lp.y);
        float dCurveTop = sdQuadraticBezier(fp, vec2(-5.05, 7.65), vec2(-6.35, 10.45), vec2(-8.22, 11.75));
        float dFlyTop = max(dCurveTop - 0.22, abs(zPier) - 0.17);

        // Lower secondary flyer rib sweeping from (-5.10, 6.75) up to (-8.22, 10.45)
        float dCurveBot = sdQuadraticBezier(fp, vec2(-5.10, 6.75), vec2(-6.45, 9.25), vec2(-8.22, 10.45));
        float dFlyBot = max(dCurveBot - 0.14, abs(zPier) - 0.13);

        // Delicate vertical stone colonnette struts linking upper & lower flying buttress ribs
        float xStrut = domRepeat(lp.x + 6.60, 0.68);
        float dStruts = sdBox(vec3(xStrut, lp.y - 9.40, zPier), vec3(0.055, 1.95, 0.08));
        // Confine struts cleanly between the two flyer curves
        dStruts = max(dStruts, max(dCurveTop - 0.95, max(dCurveBot - 0.95, abs(lp.x + 6.65) - 1.35)));
        // Clip strictly between upper & lower arcs using linear ramp approximation
        float yMidHi = 7.65 + (-5.05 - lp.x) * 1.32 + 0.55;
        float yMidLo = 6.75 + (-5.10 - lp.x) * 1.18 - 0.20;
        dStruts = max(dStruts, max(lp.y - yMidHi, yMidLo - lp.y));

        // Gold edge trim along upper & lower crest of the flying buttress
        float dFlyGold = max(abs(dCurveTop - 0.22) - 0.032, abs(zPier) - 0.20);
        dFlyGold = min(dFlyGold, max(abs(dCurveBot - 0.14) - 0.026, abs(zPier) - 0.15));

        // Carved Golden Gothic Crockets climbing along the upper spine of the flying buttress!
        float sArch = (-5.05 - lp.x) * 1.25;
        float cRep = domRepeat(sArch, 0.44);
        float dCrock = max(length(vec2(dCurveTop - 0.30, cRep)) - 0.068, abs(zPier) - 0.095);
        dCrock = max(dCrock, abs(lp.x + 6.60) - 1.48);
        dFlyGold = min(dFlyGold, dCrock * 0.85);

        res = pal_min(res, vec2(min(min(dFlyTop, dFlyBot), dStruts), MAT_PAL_MARBLE));
        res = pal_min(res, vec2(dFlyGold, MAT_PAL_GOLD));
    }

    return res;
}

// ----------------------------------------------------------------------------
// 5. Jewel-Encrusted Golden-Ribbed Glass Barrel Vault Roof (lx = -8.2..-14.6)
// ----------------------------------------------------------------------------
vec2 pal_sdVaultRoof(vec3 lp, float zBay) {
    vec2 vp = vec2(lp.x + 11.4, lp.y);
    float dVault2D = pal_sdPointedArch2D(vp, 3.20, 11.8, 12.0, 4.50);

    // Glass barrel vault shell (MAT 5)
    float dGlass = dVault2D;

    // Raised golden structural transverse ribs every 2.0m along Z
    float zRib = domRepeat(lp.z, 2.0);
    float dTransRib = max(abs(dVault2D) - 0.11, abs(zRib) - 0.082);

    // Thicker primary bay ribs every 6.0m (zBay = +-3.0)
    float zPier = abs(zBay) - 3.0;
    float dBayRib = max(abs(dVault2D) - 0.16, abs(zPier) - 0.135);

    // 3 longitudinal golden purlin bands across the vault curve
    float dPurlin1 = max(abs(dVault2D) - 0.075, abs(lp.y - 13.2) - 0.055);
    float dPurlin2 = max(abs(dVault2D) - 0.075, abs(lp.y - 14.5) - 0.055);
    float dPurlin3 = max(abs(dVault2D) - 0.075, abs(lp.y - 15.6) - 0.055);

    // Delicate diagonal diamond-lattice golden conservatory ribs across the glass vault!
    float sArc = atan(max(0.0, lp.y - 12.0), abs(vp.x) + 0.001) * 3.8;
    float diag1 = domRepeat(sArc + lp.z * 0.72, 1.15);
    float diag2 = domRepeat(sArc - lp.z * 0.72, 1.15);
    float dLattice = max(abs(dVault2D) - 0.058, min(abs(diag1), abs(diag2)) - 0.036);
    dLattice = max(dLattice, 12.15 - lp.y);

    // Top ridge spine beam + ornate Gothic cresting finials every 0.75m along Z
    float dRidge = sdBox(vec3(lp.x + 11.4, lp.y - 16.58, 0.0), vec3(0.14, 0.16, 1.0));
    float zCrest = domRepeat(lp.z, 0.75);
    float dCrestSpire = sdCappedCone(vec3(lp.x + 11.4, lp.y - 16.98, zCrest), 0.30, 0.095, 0.015);
    float dCrestOrb = sdSphere(vec3(lp.x + 11.4, lp.y - 17.30, zCrest), 0.052);
    float dTallFin = sdCappedCone(vec3(lp.x + 11.4, lp.y - 17.32, zPier), 0.70, 0.15, 0.02);

    float dGold = min(min(dTransRib, dBayRib), min(dPurlin1, min(dPurlin2, dPurlin3)));
    dGold = min(dGold, dLattice * 0.85);
    dGold = min(dGold, min(dRidge, min(min(dCrestSpire, dCrestOrb), dTallFin)));

    return pal_min(vec2(dGlass, MAT_PAL_ROOFGL), vec2(dGold, MAT_PAL_GOLD));
}

// ----------------------------------------------------------------------------
// 6. Grand Crossing Golden Dome Pavilion & Soaring Gothic Spire (every 24.0m)
// ----------------------------------------------------------------------------
vec2 pal_sdCrossingTower(vec3 lp, float zCross, vec2 curBest) {
    vec2 res = curBest;

    // --- A. Grounded Crossing Pavilion & Golden Ribbed Dome (lx = -7.6, zCross = 0, y = 0.2..17.6) ---
    vec3 dp = vec3(lp.x + 7.60, lp.y - 12.60, zCross);
    float bPav = sdBox(vec3(lp.x + 7.60, lp.y - 8.80, zCross), vec3(3.15, 9.00, 3.15));
    if (bPav < res.x) {
        // Grounded lower & mid pavilion transept mass (y = 0.2..10.2) so the dome never floats
        float dPavBody = sdBox(vec3(lp.x + 7.60, lp.y - 5.20, zCross), vec3(2.25, 5.00, 2.35));
        // Grand arched portal opening on the pavilion front with Gothic mullions & rose tracery
        float dPort2D = pal_sdPointedArch2D(vec2(zCross, lp.y), 1.38, 0.15, 3.40, 2.05);
        float dPortCut = max(dPort2D, abs(lp.x + 5.65) - 0.55);
        dPavBody = opSubtract(dPavBody, dPortCut);
        float dPortMul = max(sdBox(vec3(lp.x + 5.86, lp.y - 2.10, min(abs(zCross), abs(abs(zCross) - 0.62))), vec3(0.06, 1.95, 0.042)), dPort2D + 0.03);
        float dPortRose = max(pal_sdFoil2D(vec2(zCross, lp.y - 4.25), 0.44, 0.17, 6.0, 0.032), abs(lp.x + 5.84) - 0.065);
        float dPortGold = min(max(abs(dPort2D) - 0.055, abs(lp.x + 5.32) - 0.07), dPortRose);
        float dPortWin = max(sdBox(vec3(lp.x + 6.05, lp.y - 2.80, zCross), vec3(0.08, 2.70, 1.45)), dPort2D + 0.02);

        // Marble cylindrical drum supporting the dome (y = 9.8..12.6)
        float dDrum = sdCylinder(dp + vec3(0.0, 1.40, 0.0), 1.45, 2.35);
        float dDrumCap = sdCylinder(dp - vec3(0.0, 0.02, 0.0), 0.16, 2.52);
        float dDrumGold = sdCylinder(dp - vec3(0.0, 0.14, 0.0), 0.07, 2.56);

        // Glowing arched clerestory windows around the drum (8 radial sectors)
        vec2 drumPol = domPolar(dp.xz, 8.0);
        float dDrumWin = sdBox(vec3(drumPol.x - 2.32, dp.y + 1.35, drumPol.y), vec3(0.14, 0.88, 0.44));
        float dDrumFrame = max(abs(sdBox(vec3(drumPol.x - 2.34, dp.y + 1.35, drumPol.y), vec3(0.15, 0.92, 0.48))) - 0.032, abs(drumPol.x - 2.38) - 0.06);

        // Hemispherical golden dome (y = 12.6..15.0, radius 2.34)
        float dDomeSphere = sdCutSphere(dp, 2.34, -0.05);
        // Raised golden ribs on the dome (12 radial ribs)
        vec2 ribPol = domPolar(dp.xz, 12.0);
        float dDomeRibs = max(abs(length(dp) - 2.37) - 0.075, max(abs(ribPol.y) - 0.060, -dp.y));

        // Lantern cupola atop the golden dome (y = 14.9..16.9)
        float dLanternBase = sdCylinder(dp - vec3(0.0, 2.52, 0.0), 0.34, 0.50);
        float dLanternWin = sdCylinder(dp - vec3(0.0, 2.52, 0.0), 0.24, 0.52);
        float dLanternCap = sdCappedCone(dp - vec3(0.0, 3.25, 0.0), 0.42, 0.54, 0.025);
        float dLanternCross = min(
            sdBox(dp - vec3(0.0, 3.98, 0.0), vec3(0.04, 0.34, 0.04)),
            sdBox(dp - vec3(0.0, 4.08, 0.0), vec3(0.24, 0.04, 0.04))
        );

        float dPavMarble = min(min(min(dPavBody, dPortMul), dDrum), min(dDrumCap, dLanternBase));
        float dGoldDome = min(min(dDomeSphere, dDomeRibs), min(min(dDrumGold, min(dPortGold, dDrumFrame)), min(dLanternCap, dLanternCross)));
        res = pal_min(res, vec2(dPavMarble, MAT_PAL_MARBLE));
        res = pal_min(res, vec2(dGoldDome, MAT_PAL_GOLD));
        res = pal_min(res, vec2(min(dPortWin, min(dDrumWin, dLanternWin)), MAT_PAL_WINDOW));

        // 4 flanking smaller golden cupola turrets grounded on the pavilion corners
        vec3 tp = vec3(abs(lp.x + 7.60) - 2.10, lp.y - 10.60, abs(zCross) - 2.10);
        float bTur = sdBox(tp - vec3(0.0, -0.5, 0.0), vec3(0.85, 3.80, 0.85));
        if (bTur < res.x) {
            float dTurShaft = sdCylinder(tp + vec3(0.0, 2.00, 0.0), 2.10, 0.60);
            float dTurCollar = sdCylinder(tp - vec3(0.0, 0.06, 0.0), 0.08, 0.68);
            float dTurDome = sdCutSphere(tp - vec3(0.0, 0.12, 0.0), 0.62, -0.05);
            float dTurTip = sdCappedCone(tp - vec3(0.0, 1.02, 0.0), 0.36, 0.13, 0.015);
            res = pal_min(res, vec2(dTurShaft, MAT_PAL_MARBLE));
            res = pal_min(res, vec2(min(min(dTurDome, dTurTip), dTurCollar), MAT_PAL_GOLD));
        }
    }

    // --- B. Soaring Multi-Tier Gothic Bell Tower & Needle Spire (lx = -10.2, zCross = 0, y = 12..26.5) ---
    vec3 sp = vec3(lp.x + 10.20, lp.y, zCross);
    float bSpire = sdBox(sp - vec3(0.0, 19.20, 0.0), vec3(2.45, 7.60, 2.45));
    if (bSpire < res.x) {
        // Tier 1: Belfry Tower (y = 12.0..17.5, half-width 1.56)
        float dT1 = sdBox(sp - vec3(0.0, 14.75, 0.0), vec3(1.56, 2.75, 1.56));
        vec3 c1 = vec3(abs(sp.x) - 1.48, sp.y - 14.75, abs(sp.z) - 1.48);
        float dT1But = sdBox(c1, vec3(0.28, 2.80, 0.28));
        float dT1Cornice = sdBox(sp - vec3(0.0, 17.52, 0.0), vec3(1.80, 0.18, 1.80));

        // Glowing tall Gothic belfry lancets on all 4 sides of Tier 1
        float dBelfryWin = min(
            sdBox(sp - vec3(0.0, 15.05, 0.0), vec3(1.62, 1.50, 0.56)),
            sdBox(sp - vec3(0.0, 15.05, 0.0), vec3(0.56, 1.50, 1.62))
        );

        // Tier 2: Upper Octagonal-style Lantern Belfry (y = 17.5..20.4, radius 1.02)
        float dT2 = sdCylinder(sp - vec3(0.0, 18.95, 0.0), 1.45, 1.02);
        float dT2Cornice = sdCylinder(sp - vec3(0.0, 20.42, 0.0), 0.14, 1.18);
        vec2 t2Pol = domPolar(sp.xz, 8.0);
        float dT2Win = sdBox(vec3(t2Pol.x - 1.00, sp.y - 19.00, t2Pol.y), vec3(0.10, 0.88, 0.22));

        // Tier 3: Soaring Slender Gothic Needle Spire (y = 20.4..25.6)
        float dNeedle = sdCappedCone(sp - vec3(0.0, 23.00, 0.0), 2.60, 0.92, 0.03);

        float dTowerMarble = min(min(dT1, dT1But), min(dT1Cornice, min(dT2, dT2Cornice)));
        dTowerMarble = min(dTowerMarble, max(dNeedle, sp.y - 22.6));

        // Golden upper spire, 8 crocket-studded golden edge ribs, cornices, and tall ornate golden cross
        float dGoldSpire = max(dNeedle, 22.2 - sp.y);
        float tS = clamp((sp.y - 20.4) / 5.2, 0.0, 1.0);
        float radS = mix(0.94, 0.04, tS);
        vec2 sPol = domPolar(sp.xz, 8.0);
        float spireCrock = 0.048 + 0.030 * (0.5 + 0.5 * sin(sp.y * 13.0)) * (1.0 - tS * 0.5);
        float dSRib = length(vec2(sPol.x - radS, sPol.y)) - spireCrock;
        dSRib = max(dSRib, abs(sp.y - 23.00) - 2.55);
        dGoldSpire = min(dGoldSpire, dSRib * 0.85);

        float dT1Gold = sdBox(sp - vec3(0.0, 17.64, 0.0), vec3(1.85, 0.07, 1.85));
        float dT2Gold = sdCylinder(sp - vec3(0.0, 20.52, 0.0), 0.07, 1.22);

        // Tall ornate Golden Cross at the summit (y = 25.5..26.5)
        float dTopOrb = sdSphere(sp - vec3(0.0, 25.58, 0.0), 0.13);
        float dTopCrossV = sdBox(sp - vec3(0.0, 26.02, 0.0), vec3(0.05, 0.48, 0.05));
        float dTopCrossH = sdBox(sp - vec3(0.0, 26.14, 0.0), vec3(0.34, 0.05, 0.05));
        float dTowerGold = min(min(dGoldSpire, min(dT1Gold, dT2Gold)), min(dTopOrb, min(dTopCrossV, dTopCrossH)));

        res = pal_min(res, vec2(dTowerMarble, MAT_PAL_MARBLE));
        res = pal_min(res, vec2(dTowerGold, MAT_PAL_GOLD));
        res = pal_min(res, vec2(min(dBelfryWin, dT2Win), MAT_PAL_WINDOW));

        // 4 corner Gothic pinnacle spires around Tier 1 roof (y = 17.5..20.8)
        vec3 cp = vec3(abs(sp.x) - 1.44, sp.y - 17.55, abs(sp.z) - 1.44);
        float bCPin = sdBox(cp - vec3(0.0, 1.65, 0.0), vec3(0.55, 1.90, 0.55));
        if (bCPin < res.x) {
            res = pal_min(res, pal_sdPinnacle(cp, 0.32, 2.95));
        }
    }

    // --- C. Flanking Twin Gothic Secondary Spires (zCross = +-3.35, lx = -10.4, y = 12..21.2) ---
    vec3 fp = vec3(lp.x + 10.40, lp.y - 12.20, abs(zCross) - 3.35);
    float bTwin = sdBox(fp - vec3(0.0, 4.60, 0.0), vec3(1.15, 5.10, 1.15));
    if (bTwin < res.x) {
        float dFShaft = sdBox(fp - vec3(0.0, 2.25, 0.0), vec3(0.76, 2.25, 0.76));
        float dFWin = sdBox(fp - vec3(0.0, 2.35, 0.0), vec3(0.80, 1.10, 0.28));
        res = pal_min(res, vec2(dFShaft, MAT_PAL_MARBLE));
        res = pal_min(res, vec2(dFWin, MAT_PAL_WINDOW));
        res = pal_min(res, pal_sdPinnacle(fp - vec3(0.0, 4.50, 0.0), 0.66, 4.10));
    }

    return res;
}

// ----------------------------------------------------------------------------
// EXPORTED MASTER SDF: sdPalace(vec3 lp)
// Evaluates the entire Celestial Cathedral Palace Nave in local bridge coords.
// ----------------------------------------------------------------------------
vec2 sdPalace(vec3 lp) {
    // Tight conservative outer bounding-volume early exits (Lipschitz <= 1)
    if (lp.x > -1.8)  return vec2(lp.x + 2.25, MAT_PAL_MARBLE);
    if (lp.x < -17.5) return vec2(-16.5 - lp.x, MAT_PAL_MARBLE);
    if (lp.y > 28.0)  return vec2(lp.y - 26.8, MAT_PAL_MARBLE);
    if (lp.y < -15.5) return vec2(-14.2 - lp.y, MAT_PAL_MARBLE);

    float zBay   = domRepeat(lp.z, PALACE_BAY);
    float bayId  = domRepeatId(lp.z, PALACE_BAY);
    float zHalf  = domRepeat(lp.z, PALACE_BAY * 0.5);
    float zCross = domRepeat(lp.z, PALACE_CROSSING_PERIOD);

    vec2 res = vec2(1e5, MAT_PAL_MARBLE);

    // 1. Terrace, Balustrade & Substructure Arches
    float bTerrace = sdBox(vec3(lp.x + 4.30, lp.y + 6.20, 0.0), vec3(1.85, 8.20, 1.0));
    if (bTerrace < res.x) {
        res = pal_sdTerrace(lp, zBay, zHalf, res);
    }

    // 2. Cypress Trees, Dark-Green Foliage Beds, Trailing Ivy & Sculpted White Roses
    float bVeg = sdBox(vec3(lp.x + 3.45, lp.y - 1.60, 0.0), vec3(1.35, 3.25, 1.0));
    if (bVeg < res.x) {
        res = pal_sdVegetation(lp, zBay, zHalf, bayId, res);
    }

    // 3. Lower Gothic Arcade Level (with deep 1.65m recess & 3D lancet/rose tracery)
    float bLower = sdBox(vec3(lp.x + 6.00, lp.y - 3.45, 0.0), vec3(1.55, 3.70, 1.0));
    if (bLower < res.x) {
        res = pal_min(res, pal_sdLowerArcade(lp, zBay));
    }

    // 4. Flying Buttresses (with Crockets), Pinnacles & Clerestory Rose Windows
    float bCler = sdBox(vec3(lp.x + 7.10, lp.y - 10.60, 0.0), vec3(2.75, 5.15, 1.0));
    if (bCler < res.x) {
        res = pal_sdClerestoryAndButtresses(lp, zBay, res);
    }

    // 5. Jewel-Encrusted Golden-Ribbed Glass Barrel Vault Roof
    float bRoof = sdBox(vec3(lp.x + 11.40, lp.y - 14.90, 0.0), vec3(3.85, 3.30, 1.0));
    if (bRoof < res.x) {
        res = pal_min(res, pal_sdVaultRoof(lp, zBay));
    }

    // 6. Grand Crossing Golden Dome & Soaring Gothic Spire (every 24.0m)
    float bCross = sdBox(vec3(lp.x + 9.10, lp.y - 13.50, zCross), vec3(4.50, 13.50, 5.20));
    if (bCross < res.x) {
        res = pal_sdCrossingTower(lp, zCross, res);
    }

    return res;
}


// --- PART 4: FLOATING ROCKY ISLAND & GOLDEN CITADEL ---

#define P4_MAT_MARBLE   1.0
#define P4_MAT_GOLD     2.0
#define P4_MAT_WINDOW   4.0
#define P4_MAT_CYPRESS  6.0
#define P4_MAT_FLOWERS  7.0
#define P4_MAT_ROCK     8.0

// ----------------------------------------------------------------------------
// Internal union helper (vec2(dist, matId))
// ----------------------------------------------------------------------------
vec2 p4_minMat(vec2 a, vec2 b) {
    return (a.x < b.x) ? a : b;
}

// ----------------------------------------------------------------------------
// Internal 2D Gothic pointed arch SDF (centered on X, base at y = 0, top at h)
// ----------------------------------------------------------------------------
float p4_sdGothicArch2D(vec2 p, float halfW, float totalH) {
    float springY = totalH * 0.46;
    float archH = max(0.05, totalH - springY);
    float r = (halfW * halfW + archH * archH) / max(0.001, 2.0 * halfW);
    float cx = r - halfW;
    vec2 q = vec2(abs(p.x), p.y);
    float dTop = length(q - vec2(-cx, springY)) - r;
    float dSides = max(q.x - halfW, -p.y);
    return (p.y < springY) ? max(dSides, p.y - totalH) : max(dTop, -p.y);
}

// ----------------------------------------------------------------------------
// Internal ribbed Baroque golden dome (base at y = 0, height ~ r * hScale)
// ----------------------------------------------------------------------------
float p4_sdRibbedDome(vec3 p, float r, float hScale, float ribCount) {
    vec3 q = p;
    q.y /= max(0.25, hScale);
    float d = sdCutSphere(q, r, -0.04 * r);
    // Crisp raised meridian ribs
    float ang = atan(p.z, p.x);
    float rib = pow(abs(cos(ang * ribCount * 0.5)), 4.0);
    float ribMask = smoothstep(0.02 * r, 0.20 * r, p.y)
                  * (1.0 - smoothstep(r * hScale * 0.78, r * hScale, p.y));
    d -= rib * 0.036 * r * ribMask;
    // Base collar torus
    float collar = sdTorus(p - vec3(0.0, 0.04, 0.0), vec2(r * 0.99, 0.052 * r));
    d = min(d, collar);
    // Apex finial orb & slender needle
    float topY = r * hScale;
    float orb = sdSphere(p - vec3(0.0, topY + 0.05 * r, 0.0), 0.10 * r);
    float finial = sdCappedCone(p - vec3(0.0, topY + 0.28 * r, 0.0), 0.28 * r, 0.055 * r, 0.010 * r);
    d = min(d, min(orb, finial));
    return d * min(1.0, hScale) * 0.82;
}

// ----------------------------------------------------------------------------
// Internal Gothic pinnacle tower (base at y = 0)
// ----------------------------------------------------------------------------
vec2 p4_sdPinnacleTower(vec3 p, float shaftH, float shaftR, float spireH) {
    // Distance-safe local bounding cylinder
    float dBound = sdCylinder(p - vec3(0.0, (shaftH + spireH) * 0.5, 0.0),
                              (shaftH + spireH) * 0.5 + 0.55, shaftR + 0.45);
    if (dBound > 0.35) return vec2(dBound, P4_MAT_MARBLE);

    // Crisp octagonal-ribbed marble shaft
    float ang = atan(p.z, p.x);
    float ribs = cos(ang * 8.0) * 0.032 * shaftR;
    float dShaft = sdCylinder(p - vec3(0.0, shaftH * 0.5, 0.0), shaftH * 0.5, shaftR) - ribs;

    // Mid-shaft band & top cornice
    dShaft = min(dShaft, sdCylinder(p - vec3(0.0, shaftH * 0.42, 0.0), 0.06, shaftR * 1.14));
    dShaft = min(dShaft, sdCylinder(p - vec3(0.0, shaftH, 0.0), 0.08, shaftR * 1.20));

    // 4-fold Gothic corner gablets crowning the shaft
    vec3 pg = p;
    pg.xz = domPolar(pg.xz, 4.0);
    float dGable = sdCappedCone(pg - vec3(shaftR * 0.92, shaftH + 0.36, 0.0), 0.42, shaftR * 0.24, 0.018);
    dShaft = min(dShaft, dGable);

    // Recessed glowing Gothic lancet windows on upper shaft (4-fold)
    vec3 pw = p;
    pw.xz = domPolar(pw.xz, 4.0);
    float winY0 = shaftH * 0.48;
    float winH = shaftH * 0.42;
    float dArchCut = opExtrude(
        vec3(pw.z, pw.y - winY0, pw.x - shaftR * 0.80),
        p4_sdGothicArch2D(vec2(pw.z, pw.y - winY0), shaftR * 0.28, winH),
        shaftR * 0.35
    );
    dShaft = max(dShaft, -dArchCut);

    float dWin = sdCylinder(p - vec3(0.0, winY0 + winH * 0.45, 0.0), winH * 0.46, shaftR * 0.74);

    // Tapered gold-ribbed Gothic spire
    float dSpire = sdCappedCone(p - vec3(0.0, shaftH + spireH * 0.5, 0.0),
                                spireH * 0.5, shaftR * 0.94, 0.022) - ribs * 0.6;
    // Tiny golden cross finial at tip
    float tipY = shaftH + spireH;
    float dCrossV = sdBox(p - vec3(0.0, tipY + 0.16, 0.0), vec3(0.022, 0.18, 0.022));
    float dCrossH = sdBox(p - vec3(0.0, tipY + 0.22, 0.0), vec3(0.10, 0.020, 0.020));
    dSpire = min(dSpire, min(dCrossV, dCrossH));

    vec2 res = vec2(dShaft * 0.88, P4_MAT_MARBLE);
    res = p4_minMat(res, vec2(dWin, P4_MAT_WINDOW));
    res = p4_minMat(res, vec2(dSpire * 0.88, P4_MAT_GOLD));
    return res;
}

// ----------------------------------------------------------------------------
// Internal small golden-domed marble pavilion (base at y = 0, height ~3.2)
// ----------------------------------------------------------------------------
vec2 p4_sdSmallPavilion(vec3 p) {
    float dBound = sdSphere(p - vec3(0.0, 1.5, 0.0), 2.15);
    if (dBound > 0.35) return vec2(dBound, P4_MAT_MARBLE);

    float dMarble = sdCylinder(p - vec3(0.0, 0.22, 0.0), 0.22, 0.92);
    dMarble = min(dMarble, sdCylinder(p - vec3(0.0, 1.56, 0.0), 0.10, 0.88));
    dMarble = min(dMarble, sdCylinder(p - vec3(0.0, 1.72, 0.0), 0.07, 0.96));

    // 6 slender perimeter columns
    vec3 pc = p;
    pc.xz = domPolar(pc.xz, 6.0);
    float dCol = sdCylinder(pc - vec3(0.72, 0.94, 0.0), 0.56, 0.088);
    dMarble = min(dMarble, dCol);

    // Warm glowing lantern core inside
    float dGlow = sdCylinder(p - vec3(0.0, 0.96, 0.0), 0.50, 0.46);

    // Ribbed golden cupola dome + tall finial
    float dDome = p4_sdRibbedDome(p - vec3(0.0, 1.78, 0.0), 0.78, 1.02, 12.0);
    float dSpire = sdCappedCone(p - vec3(0.0, 2.86, 0.0), 0.34, 0.065, 0.012);
    dDome = min(dDome, dSpire);

    vec2 res = vec2(dMarble, P4_MAT_MARBLE);
    res = p4_minMat(res, vec2(dGlow, P4_MAT_WINDOW));
    res = p4_minMat(res, vec2(dDome, P4_MAT_GOLD));
    return res;
}

// ----------------------------------------------------------------------------
// Internal Gothic-arched domed chapel drum (base at y = 0)
// ----------------------------------------------------------------------------
vec2 p4_sdDomedChapel(vec3 p, float r, float drumH, float domeScale) {
    float dBound = sdSphere(p - vec3(0.0, drumH * 0.75, 0.0), r + drumH * 0.9 + 0.5);
    if (dBound > 0.35) return vec2(dBound, P4_MAT_MARBLE);

    float dDrum = sdCylinder(p - vec3(0.0, drumH * 0.5, 0.0), drumH * 0.5, r);
    dDrum = min(dDrum, sdCylinder(p - vec3(0.0, drumH, 0.0), 0.08, r * 1.08));

    // 6-fold pointed Gothic arch windows carved around the chapel drum
    vec3 pa = p;
    pa.xz = domPolar(pa.xz, 6.0);
    float dCut = opExtrude(
        vec3(pa.z, pa.y - 0.14, pa.x - r * 0.84),
        p4_sdGothicArch2D(vec2(pa.z, pa.y - 0.14), r * 0.30, drumH * 0.76),
        r * 0.35
    );
    dDrum = max(dDrum, -dCut);

    // Pointed Gothic gablet above each arch
    float dGable = sdCappedCone(pa - vec3(r * 0.98, drumH + 0.22, 0.0), 0.28, r * 0.22, 0.02);
    dDrum = min(dDrum, dGable);

    // Glowing window core inside the drum
    float dWin = sdCylinder(p - vec3(0.0, drumH * 0.48, 0.0), drumH * 0.42, r * 0.78);

    // Ribbed golden dome on top
    float dDome = p4_sdRibbedDome(p - vec3(0.0, drumH + 0.04, 0.0), r * 1.02, domeScale, 12.0);

    vec2 res = vec2(dDrum * 0.9, P4_MAT_MARBLE);
    res = p4_minMat(res, vec2(dWin, P4_MAT_WINDOW));
    res = p4_minMat(res, vec2(dDome, P4_MAT_GOLD));
    return res;
}

// ----------------------------------------------------------------------------
// Internal Italian cypress tree SDF (base at y = 0)
// ----------------------------------------------------------------------------
float p4_sdCypress(vec3 p, float h, float r) {
    float d = sdCappedCone(p - vec3(0.0, h * 0.5, 0.0), h * 0.5, r * 0.74, 0.025);
    d = smin(d, sdSphere(p - vec3(0.0, h * 0.26, 0.0), r * 0.90), 0.20);
    float tuft = (sin(p.x * 18.0 + p.y * 10.0) * cos(p.z * 18.0 - p.y * 12.0)) * 0.042;
    return (d + tuft) * 0.85;
}

// ============================================================================
// EXPORTED 1: Floating Craggy Rocky Island (y <= 0.1 down to -11.0, r ~ 8.5m)
// ============================================================================
vec2 sdFloatingIsland(vec3 p) {
    // Tight bounding sphere early exit
    float dBound = sdSphere(p - vec3(0.0, -4.4, 0.0), 10.8);
    if (dBound > 0.5) return vec2(dBound, P4_MAT_ROCK);

    // Angular irregular polygonal mesa rim
    float ang = atan(p.z, p.x);
    float rimMod = 1.0
        + 0.085 * cos(ang * 3.0 + 0.35)
        + 0.055 * sin(ang * 5.0 - 0.85)
        + 0.032 * cos(ang * 7.0 + 1.2)
        + 0.018 * sin(ang * 11.0);

    vec3 pm = vec3(p.x / rimMod, p.y, p.z / rimMod);

    // Primary inverted craggy cone tapering to central stalactite peak at y = -11.0
    float dMain = sdCappedCone(pm - vec3(0.0, -5.5, 0.0), 5.5, 0.18, 8.65);

    // Secondary jagged hanging rock spurs / stalactites around the underside
    float dSpur1 = sdCappedCone(p - vec3(5.6, -3.95, 1.35), 3.85, 0.16, 2.75);  // Iconic right spur
    float dSpur2 = sdCappedCone(p - vec3(-5.1, -3.25, -1.9), 3.15, 0.18, 2.85); // Back-left spur
    float dSpur3 = sdCappedCone(p - vec3(-3.9, -2.55, 4.4), 2.45, 0.16, 2.40);  // Front-left spur
    float dSpur4 = sdCappedCone(p - vec3(2.5, -2.9, -5.2), 2.80, 0.16, 2.50);   // Back-right spur
    float dSpur5 = sdCappedCone(p - vec3(0.4, -2.2, 5.6), 2.15, 0.16, 2.20);    // Front overhang

    float dRock = smin(dMain, dSpur1, 1.15);
    dRock = smin(dRock, dSpur2, 1.10);
    dRock = smin(dRock, dSpur3, 1.00);
    dRock = smin(dRock, dSpur4, 1.00);
    dRock = smin(dRock, dSpur5, 0.90);

    // Stepped sedimentary mesa plateau top at y = 0.0
    float rad = length(pm.xz);
    float rimStep = smoothstep(7.05, 7.45, rad) * 0.17
                  + smoothstep(7.75, 8.20, rad) * 0.24;
    float rimNoise = (fbm(p.xz * 0.65, 3) * 0.5 + 0.5) * smoothstep(6.8, 8.0, rad) * 0.16;
    float topY = -rimStep - rimNoise;
    float dTop = p.y - topY;
    dRock = smax(dRock, dTop, 0.10);

    // Crisp angular stratified cliff carving (fades on top plateau and at stalactite tips)
    float cliffMask = 1.0 - smoothstep(-0.62, -0.04, p.y);
    float tipGuard  = smoothstep(-10.8, -6.2, p.y);

    // Tilted sedimentary strata planes (~38 deg diagonal sweep like reference)
    vec3 qStrata = p;
    qStrata.xy = rot2(0.68) * qStrata.xy;
    qStrata.yz = rot2(0.24) * qStrata.yz;

    // Sharp angular ridge creases (high-contrast ridgedFbm + crisp fracture planes)
    float rDiag = ridgedFbm(qStrata.xy * 0.26 + vec2(qStrata.z * 0.20, 0.0), 4);
    float rVert = ridgedFbm(vec2(ang * 4.2 + p.y * 0.18, p.y * 0.52), 3);
    float rSharp = pow(saturate(rDiag), 1.55);
    float rFissure = pow(saturate(rVert), 1.45);

    // Terraced angular rock strata steps (triangle wave instead of soft sine!)
    float strataTri = abs(fract(qStrata.y * 0.72 + rDiag * 0.55) - 0.5) * 2.0;
    float ledgeTri  = abs(fract(p.y * 1.15 + rVert * 0.35) - 0.5) * 2.0;
    float upperCliff = smoothstep(-3.6, -0.35, p.y);

    float cliffDisp = (0.42 - rSharp) * 1.05
                    + (0.40 - rFissure) * 0.58
                    + (strataTri - 0.5) * 0.22
                    + (ledgeTri - 0.5) * 0.16 * upperCliff;

    dRock += cliffDisp * cliffMask * mix(0.35, 0.88, tipGuard);

    // Subtle Voronoi sedimentary crack lines on the flat mesa top
    if (p.y > -0.65) {
        vec3 vb = voronoiBorder(p.xz * 0.65, 0.85);
        float crack = 1.0 - smoothstep(0.0, 0.055, vb.x);
        dRock += crack * 0.032 * (1.0 - cliffMask);
    }

    // Conservative Lipschitz safety factor
    return vec2(dRock * 0.58, P4_MAT_ROCK);
}

// ============================================================================
// EXPORTED 2: Golden-Spired Gothic-Baroque Citadel (y = 0.0 .. 18.2, r ~ 8.5m)
// ============================================================================
vec2 sdCitadel(vec3 p) {
    // Tight outer bounding sphere early exit
    float dBound = sdSphere(p - vec3(0.0, 8.6, 0.0), 11.4);
    if (dBound > 0.5) return vec2(dBound, P4_MAT_MARBLE);

    vec2 res = vec2(1e5, P4_MAT_MARBLE);
    float rXZ = length(p.xz);

    // ------------------------------------------------------------------------
    // TIER 1: Perimeter Terrace, Grand Stairs, Balustrade, Arcade & Gardens
    // (y = 0.0 .. 2.45) — distance-safe bounding cylinder check
    // ------------------------------------------------------------------------
    float dB1 = sdCylinder(p - vec3(0.0, 1.7, 0.0), 2.1, 8.8);
    if (dB1 < res.x) {
        // Stepped marble platform plinth
        float dBase = sdCylinder(p - vec3(0.0, 0.16, 0.0), 0.16, 7.15);
        dBase = min(dBase, sdCylinder(p - vec3(0.0, 0.34, 0.0), 0.08, 6.95));

        // Grand front stepped staircase (+z side)
        float dStair = sdBox(p - vec3(0.0, 0.16, 7.05), vec3(1.45, 0.18, 0.55));
        dStair = min(dStair, sdBox(p - vec3(0.0, 0.28, 6.82), vec3(1.30, 0.14, 0.35)));
        dBase = min(dBase, dStair);

        // Low perimeter balustrade wall (r = 6.86, y = 0.35..0.78)
        float dBal = max(abs(rXZ - 6.86) - 0.10, abs(p.y - 0.56) - 0.21);
        vec3 pb = p;
        pb.xz = domPolar(pb.xz, 36.0);
        float dBalHole = sdBox(pb - vec3(6.86, 0.54, 0.0), vec3(0.22, 0.12, 0.15));
        dBal = max(dBal, -dBalHole);
        float frontGap = sdBox(p - vec3(0.0, 0.6, 6.86), vec3(1.32, 0.6, 0.85));
        float rampGap  = sdBox(p - vec3(6.86, 0.6, 0.0), vec3(0.85, 0.6, 0.95));
        dBal = max(dBal, -min(frontGap, rampGap));
        dBase = min(dBase, dBal);

        // Tiny gold finial orbs on balustrade posts (18-fold)
        vec3 pbo = p;
        pbo.xz = domPolar(pbo.xz, 18.0);
        float dBalOrb = sdSphere(pbo - vec3(6.86, 0.84, 0.0), 0.072);
        dBalOrb = max(dBalOrb, -min(frontGap, rampGap));

        // Lower Gothic Arcade Ring (r = 5.75, y = 0.35 .. 2.35)
        float dArcade = sdCylinder(p - vec3(0.0, 1.35, 0.0), 1.00, 5.78);
        dArcade = min(dArcade, sdCylinder(p - vec3(0.0, 2.35, 0.0), 0.10, 6.02));
        // 12-fold pointed Gothic arches carved around perimeter
        vec3 pa1 = p;
        pa1.xz = domPolar(pa1.xz, 12.0);
        float dArch1 = opExtrude(
            vec3(pa1.z, pa1.y - 0.42, pa1.x - 5.55),
            p4_sdGothicArch2D(vec2(pa1.z, pa1.y - 0.42), 0.78, 1.65),
            0.55
        );
        dArcade = max(dArcade, -dArch1);
        // Slender vertical central mullion in each lower arch
        float dMul1 = sdBox(pa1 - vec3(5.52, 1.15, 0.0), vec3(0.06, 0.74, 0.045));
        dArcade = min(dArcade, dMul1);

        // Pilaster ribs between bays
        vec3 pp1 = p;
        pp1.xz = rot2(PI / 12.0) * pp1.xz;
        pp1.xz = domPolar(pp1.xz, 12.0);
        float dPier1 = sdBox(pp1 - vec3(5.82, 1.38, 0.0), vec3(0.18, 1.06, 0.15));
        dArcade = min(dArcade, dPier1);

        // Recessed glowing cathedral windows behind lower arcade
        float dWin1 = sdCylinder(p - vec3(0.0, 1.25, 0.0), 0.84, 5.36);

        res = p4_minMat(res, vec2(min(dBase, dArcade) * 0.92, P4_MAT_MARBLE));
        res = p4_minMat(res, vec2(dBalOrb, P4_MAT_GOLD));
        res = p4_minMat(res, vec2(dWin1, P4_MAT_WINDOW));

        // Italian Cypress Trees & White Flower Clusters on perimeter terrace (8-fold)
        vec3 pt = p;
        pt.xz = rot2(PI / 8.0) * pt.xz;
        float tid = domPolarId(pt.xz, 8.0);
        pt.xz = domPolar(pt.xz, 8.0);
        float hVar = 1.75 + 0.45 * hash11(tid * 13.7 + 2.1);
        float dCyp = p4_sdCypress(pt - vec3(6.32, 0.36, 0.0), hVar, 0.33);

        // Dark-green foliage base cushions under white flower clusters for crisp contrast
        float dBush = sdSphere(pt - vec3(6.35, 0.42, 0.50), 0.36);
        dBush = smin(dBush, sdSphere(pt - vec3(6.29, 0.40, -0.50), 0.33), 0.12);
        dCyp = min(dCyp, dBush);

        // Lush white flower clusters crowning each foliage cushion
        float dFlw = sdSphere(pt - vec3(6.36, 0.62, 0.50), 0.28);
        dFlw = smin(dFlw, sdSphere(pt - vec3(6.30, 0.58, -0.50), 0.26), 0.12);
        dFlw = smin(dFlw, sdSphere(pt - vec3(6.50, 0.54, 0.22), 0.22), 0.10);
        dFlw += (sin(p.x * 24.0) * cos(p.y * 24.0) * sin(p.z * 24.0)) * 0.032;

        res = p4_minMat(res, vec2(dCyp, P4_MAT_CYPRESS));
        res = p4_minMat(res, vec2(dFlw * 0.85, P4_MAT_FLOWERS));

        // Arched Marble Viaduct Ramp on +X side (x = 4.5 .. 7.7)
        float dViaBound = sdBox(p - vec3(6.05, 1.35, 0.0), vec3(1.9, 1.5, 0.85));
        if (dViaBound < res.x) {
            float rampT = saturate((p.x - 4.4) / 3.3);
            float rampTopY = mix(2.25, 1.35, rampT);
            float dViaduct = sdBox(p - vec3(6.05, rampTopY * 0.5, 0.0), vec3(1.70, rampTopY * 0.5, 0.60));
            float dPara = max(
                abs(abs(p.z) - 0.54) - 0.065,
                max(abs(p.x - 6.05) - 1.70, abs(p.y - (rampTopY + 0.17)) - 0.17)
            );
            dViaduct = min(dViaduct, dPara);
            vec3 pva = p - vec3(6.05, 0.0, 0.0);
            pva.x = domRepeatLimited(vec2(pva.x, 0.0), vec2(1.05, 1.0), vec2(1.0, 0.0)).x;
            float dVArc = opExtrude(
                vec3(pva.x, p.y - 0.15, p.z),
                p4_sdGothicArch2D(vec2(pva.x, p.y - 0.15), 0.36, rampTopY - 0.42),
                0.85
            );
            dViaduct = max(dViaduct, -dVArc);
            res = p4_minMat(res, vec2(dViaduct * 0.88, P4_MAT_MARBLE));
        }

        // End-of-viaduct Pavilion (+X) and balancing left Pavilion (-X, +Z)
        res = p4_minMat(res, p4_sdSmallPavilion(p - vec3(7.65, 0.32, 0.0)));
        res = p4_minMat(res, p4_sdSmallPavilion(p - vec3(-6.15, 0.32, 2.35)));
    }

    // ------------------------------------------------------------------------
    // TIER 2: Middle Cathedral Hall, Gothic Facades, Flying Buttresses
    //         & Ribbed Golden Domes (y = 2.2 .. 9.0) — distance-safe bound
    // ------------------------------------------------------------------------
    float dB2 = sdCylinder(p - vec3(0.0, 5.5, 0.0), 3.9, 6.2);
    if (dB2 < res.x) {
        // Octagonal cathedral main drum (r = 4.22, y = 2.25 .. 6.25)
        float dHall = sdCylinder(p - vec3(0.0, 4.25, 0.0), 2.00, 4.22);
        dHall = min(dHall, sdCylinder(p - vec3(0.0, 4.18, 0.0), 0.09, 4.44));
        dHall = min(dHall, sdCylinder(p - vec3(0.0, 6.22, 0.0), 0.13, 4.50));

        // 8-fold tall pointed Gothic arch facades
        vec3 pa2 = p;
        pa2.xz = domPolar(pa2.xz, 8.0);
        float dArch2 = opExtrude(
            vec3(pa2.z, pa2.y - 2.48, pa2.x - 4.00),
            p4_sdGothicArch2D(vec2(pa2.z, pa2.y - 2.48), 0.90, 3.22),
            0.55
        );
        dHall = max(dHall, -dArch2);

        // Slender vertical central mullion + transom inside each Gothic window
        float dMullion = sdBox(pa2 - vec3(3.96, 3.92, 0.0), vec3(0.08, 1.48, 0.05));
        dHall = min(dHall, dMullion);

        // Pointed Gothic gable pediments crowning each facade bay
        float dGable2 = sdCappedCone(
            vec3(pa2.x - 4.26, pa2.y - 6.65, pa2.z),
            0.66, 0.52, 0.028
        );
        dHall = min(dHall, dGable2);

        // Corner buttress piers (shifted by half-sector)
        vec3 pp2 = p;
        pp2.xz = rot2(PI / 8.0) * pp2.xz;
        pp2.xz = domPolar(pp2.xz, 8.0);
        float dPier2 = sdBox(pp2 - vec3(4.34, 4.35, 0.0), vec3(0.22, 2.15, 0.20));
        dHall = min(dHall, dPier2);

        // Recessed warm glowing cathedral windows
        float dWin2 = sdCylinder(p - vec3(0.0, 4.10, 0.0), 1.65, 3.80);

        // 4-fold curved marble flying buttresses sweeping up to lantern drum
        vec3 pfb = p;
        pfb.xz = rot2(PI / 4.0) * pfb.xz;
        pfb.xz = domPolar(pfb.xz, 4.0);
        float dFly = sdCappedTorus(
            vec3(pfb.x - 4.35, pfb.y - 4.75, pfb.z),
            vec2(0.7071, 0.7071), 2.35, 0.12
        );
        dFly = max(dFly, pfb.x - 4.45);
        dFly = max(dFly, 1.75 - pfb.x);
        dHall = min(dHall, dFly);

        res = p4_minMat(res, vec2(dHall * 0.88, P4_MAT_MARBLE));
        res = p4_minMat(res, vec2(dWin2, P4_MAT_WINDOW));

        // Central grand ribbed golden dome collar beneath upper lantern tower
        float dDomeCenter = p4_sdRibbedDome(p - vec3(0.0, 6.20, 0.0), 3.35, 0.76, 16.0);
        res = p4_minMat(res, vec2(dDomeCenter, P4_MAT_GOLD));

        // 4 prominent cardinal domed Gothic chapels (front, back, left, right)
        vec3 pd4 = p;
        pd4.xz = domPolar(pd4.xz, 4.0);
        res = p4_minMat(res, p4_sdDomedChapel(pd4 - vec3(3.15, 3.65, 0.0), 1.48, 1.58, 0.92));

        // Forward lower domed Gothic chapel (matching iconic front dome in reference!)
        res = p4_minMat(res, p4_sdDomedChapel(p - vec3(0.0, 2.32, 4.52), 1.12, 1.32, 0.95));
    }

    // ------------------------------------------------------------------------
    // TIER 3: Upper Gothic Lantern / Belfry Tower (y = 6.2 .. 12.6)
    // ------------------------------------------------------------------------
    float dB3 = sdCylinder(p - vec3(0.0, 9.5, 0.0), 3.4, 2.4);
    if (dB3 < res.x) {
        float dLantern = sdCylinder(p - vec3(0.0, 9.48, 0.0), 2.88, 1.66);
        dLantern = min(dLantern, sdCylinder(p - vec3(0.0, 9.55, 0.0), 0.10, 1.88));
        dLantern = min(dLantern, sdCylinder(p - vec3(0.0, 12.30, 0.0), 0.14, 1.92));

        // 8-fold tall glowing Gothic lancet windows (two tiers)
        vec3 pl = p;
        pl.xz = domPolar(pl.xz, 8.0);
        float dLanCut1 = opExtrude(
            vec3(pl.z, pl.y - 7.05, pl.x - 1.50),
            p4_sdGothicArch2D(vec2(pl.z, pl.y - 7.05), 0.34, 2.15),
            0.40
        );
        float dLanCut2 = opExtrude(
            vec3(pl.z, pl.y - 9.80, pl.x - 1.50),
            p4_sdGothicArch2D(vec2(pl.z, pl.y - 9.80), 0.32, 2.08),
            0.40
        );
        dLantern = max(dLantern, -min(dLanCut1, dLanCut2));

        // Crisp marble corner colonnettes
        vec3 plc = p;
        plc.xz = rot2(PI / 8.0) * plc.xz;
        plc.xz = domPolar(plc.xz, 8.0);
        float dColL = sdCylinder(plc - vec3(1.70, 9.55, 0.0), 2.95, 0.13);
        dLantern = min(dLantern, dColL);

        // Glowing interior core
        float dLanWin = sdCylinder(p - vec3(0.0, 9.50, 0.0), 2.55, 1.34);

        res = p4_minMat(res, vec2(dLantern * 0.88, P4_MAT_MARBLE));
        res = p4_minMat(res, vec2(dLanWin, P4_MAT_WINDOW));
    }

    // 4 Inner Flanking Gothic Pinnacle Towers (diagonals, r = 3.02, y = 5.8 .. 14.0)
    float dBP1 = sdCylinder(p - vec3(0.0, 9.9, 0.0), 4.6, 4.1);
    if (dBP1 < res.x) {
        vec3 pin1 = p;
        pin1.xz = rot2(PI / 4.0) * pin1.xz;
        pin1.xz = domPolar(pin1.xz, 4.0);
        res = p4_minMat(res, p4_sdPinnacleTower(pin1 - vec3(3.02, 5.8, 0.0), 4.95, 0.48, 2.95));
    }

    // 4 Outer Flanking Gothic Pinnacle Towers (diagonals, r = 5.05, y = 2.25 .. 10.6)
    float dBP2 = sdCylinder(p - vec3(0.0, 6.4, 0.0), 4.6, 6.2);
    if (dBP2 < res.x) {
        vec3 pin2 = p;
        pin2.xz = rot2(PI / 4.0) * pin2.xz;
        pin2.xz = domPolar(pin2.xz, 4.0);
        res = p4_minMat(res, p4_sdPinnacleTower(pin2 - vec3(5.05, 2.25, 0.0), 5.25, 0.56, 2.85));
    }

    // ------------------------------------------------------------------------
    // TIER 4: Soaring Central Gothic Spire & Golden Cross Finial (y = 11.8..18.2)
    // ------------------------------------------------------------------------
    float dB4 = sdCylinder(p - vec3(0.0, 15.0, 0.0), 3.6, 2.4);
    if (dB4 < res.x) {
        // Ring of 8 ornate marble Gothic gablets / crown spires around spire base
        vec3 pg4 = p;
        pg4.xz = domPolar(pg4.xz, 8.0);
        float dCrownGable = sdCappedCone(pg4 - vec3(1.45, 13.05, 0.0), 0.92, 0.30, 0.022);
        float dCrownPin   = sdCappedCone(pg4 - vec3(1.66, 13.48, 0.0), 1.18, 0.13, 0.015);
        res = p4_minMat(res, vec2(min(dCrownGable, dCrownPin) * 0.88, P4_MAT_MARBLE));

        // Soaring tapered gold-ribbed central Gothic spire (y = 12.25 .. 17.30)
        float ang = atan(p.z, p.x);
        float spireRibs = cos(ang * 8.0) * 0.040 * (1.0 - smoothstep(12.6, 17.2, p.y));
        float crockets  = sin(p.y * 11.5) * 0.016 * (1.0 - smoothstep(13.0, 17.0, p.y));
        float dCentralSpire = sdCappedCone(p - vec3(0.0, 14.78, 0.0), 2.52, 1.24, 0.050)
                            - spireRibs - crockets;

        // Crisp Golden Cross Finial at apex (y = 17.25 .. 18.25)
        float dOrb    = sdSphere(p - vec3(0.0, 17.32, 0.0), 0.11);
        float dCrossV = sdBox(p - vec3(0.0, 17.78, 0.0), vec3(0.036, 0.48, 0.036));
        float dCrossH = sdBox(p - vec3(0.0, 17.92, 0.0), vec3(0.28, 0.036, 0.036));
        float dFinial = min(dOrb, min(dCrossV, dCrossH));

        res = p4_minMat(res, vec2(min(dCentralSpire * 0.84, dFinial), P4_MAT_GOLD));
    }

    return res;
}

// ============================================================================
// EXPORTED 3: Combined Floating Island + Golden-Spired Citadel
// ============================================================================
vec2 sdFloatingCitadel(vec3 p) {
    // Fast outer bounding sphere check (r = 16.5 centered at y = 3.5)
    float dOuter = sdSphere(p - vec3(0.0, 3.5, 0.0), 16.5);
    if (dOuter > 0.5) return vec2(dOuter, P4_MAT_MARBLE);

    vec2 dIsl = sdFloatingIsland(p);
    vec2 dCit = sdCitadel(p);
    return p4_minMat(dIsl, dCit);
}

// ============================================================================
// EXPORTED 4: Stratified Floating Rock Shading
// Warm buff-ochre / dusty limestone with crevice darkening & angular facets
// ============================================================================
vec3 shadeFloatingRock(vec3 p, vec3 n, vec3 v, vec3 sunDir) {
    // Tilted sedimentary strata coordinates matching cliff geometry
    vec3 qs = p;
    qs.xy = rot2(0.68) * qs.xy;
    qs.yz = rot2(0.24) * qs.yz;

    float strataNoise = fbm(qs.xz * 0.35 + vec2(0.0, qs.y * 0.25), 3);
    float strataBand  = abs(fract(qs.y * 0.72 + strataNoise * 0.55) - 0.5) * 2.0;
    float microRidge  = ridgedFbm(qs.xy * 1.15 + vec2(qs.z * 0.75, 0.0), 3);
    float grain       = fbm(p * 3.0, 3, 2.0, 0.5) * 0.5 + 0.5;

    // Warm buff-ochre / dusty limestone palette matching reference rock plate
    vec3 colOchre = srgbToLinear(vec3(0.73, 0.62, 0.49));
    vec3 colTaupe = srgbToLinear(vec3(0.49, 0.43, 0.37));
    vec3 colDark  = srgbToLinear(vec3(0.20, 0.16, 0.13));
    vec3 colMesa  = srgbToLinear(vec3(0.61, 0.53, 0.45));

    vec3 albedo = mix(colTaupe, colOchre, smoothstep(0.22, 0.78, strataBand));
    // Crisp dark rock fissure crevices
    albedo = mix(albedo, colDark, smoothstep(0.62, 0.94, microRidge) * 0.55);
    albedo *= 0.84 + 0.32 * grain;

    // Mesa top plateau weathering + Voronoi crack darkening
    float topMask = smoothstep(0.55, 0.88, n.y) * smoothstep(-1.2, -0.05, p.y);
    if (topMask > 0.01) {
        vec3 vb = voronoiBorder(p.xz * 0.65, 0.85);
        float crackDark = smoothstep(0.0, 0.075, vb.x);
        vec3 topCol = colMesa * (0.58 + 0.42 * crackDark);
        albedo = mix(albedo, topCol, topMask);
    }

    // Subtle underside darkening toward deep stalactite tips
    float depthDark = smoothstep(-10.8, -1.2, p.y);
    albedo *= mix(0.72, 1.0, depthDark);

    float roughness = mix(0.84, 0.95, 1.0 - strataBand * 0.5);
    vec3 sunCol = vec3(2.90, 2.52, 2.08);
    vec3 col = shadePBR(n, v, sunDir, albedo, roughness, 0.0) * sunCol;

    // Soft cool-slate sky fill + warm dusty bounce from below
    vec3 skyAmb = srgbToLinear(vec3(0.52, 0.58, 0.68)) * 0.58;
    vec3 gndAmb = srgbToLinear(vec3(0.32, 0.27, 0.24)) * 0.40;
    col += albedo * hemisphereLight(n, skyAmb, gndAmb);

    return col;
}


// --- PART 5: 100x VOLUMETRIC SKY, GOD RAYS & CLOUD SEA ---
const float CLD_LOOP_LEN = 48.0;
const float CLD_SEA_TOP  = -1.0;
const float CLD_SEA_BOT  = -18.0;
const float CLD_MAX_DIST = 320.0;

// Shared golden-hour sun direction (matches master scene)

// Curved upper-sky cloud shell geometry (Earth-radius curvature for natural horizon recession)
const float SKY_EARTH_R   = 420.0;
const float SKY_CLD_BOT_R = 442.0; // +22.0 altitude
const float SKY_CLD_TOP_R = 460.0; // +40.0 altitude

// ----------------------------------------------------------------------------
// 0. Parabolic-Dome Worley & Periodic Noise Primitives
//    Uses (1.0 - minD2 * k) -> PLUMP ROUND CUMULUS DOMES with FULL [0, 1] contrast!
// ----------------------------------------------------------------------------

// Non-periodic fast 2x2x2 3D Parabolic-Dome Worley (for upper sky volumetric cumulus)
float sky_worley3(vec3 p) {
    vec3 base = floor(p - 0.5);
    vec3 fp = p - base;
    float minD2 = 10.0;

    for (int dz = 0; dz <= 1; dz++) {
        for (int dy = 0; dy <= 1; dy++) {
            for (int dx = 0; dx <= 1; dx++) {
                vec3 cell = base + vec3(float(dx), float(dy), float(dz));
                vec3 rnd = hash33(cell);
                vec3 pt = vec3(float(dx), float(dy), float(dz)) + 0.14 + 0.72 * rnd;
                vec3 diff = pt - fp;
                minD2 = min(minD2, dot(diff, diff));
            }
        }
    }
    return clamp(1.0 - minD2 * 1.38, 0.0, 1.0);
}

// Fast 2x2 2D Parabolic-Dome Worley (for upper sky macro billows & ray occlusion)
float sky_worley2(vec2 p, float seed) {
    vec2 base = floor(p - 0.5);
    vec2 fp = p - base;
    float minD2 = 10.0;

    for (int dy = 0; dy <= 1; dy++) {
        for (int dx = 0; dx <= 1; dx++) {
            vec2 cell = base + vec2(float(dx), float(dy));
            vec2 rnd = hash33(vec3(cell.x, seed, cell.y)).xy;
            vec2 pt = vec2(float(dx), float(dy)) + 0.14 + 0.72 * rnd;
            vec2 diff = pt - fp;
            minD2 = min(minD2, dot(diff, diff));
        }
    }
    return clamp(1.0 - minD2 * 1.38, 0.0, 1.0);
}

// Strictly Z-periodic 3D value noise (periodZ cells per CLD_LOOP_LEN)
float cld_pNoise3(vec3 p, float periodZ) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    vec3 u = f * f * (3.0 - 2.0 * f);

    float iz0 = mod(i.z, periodZ);
    float iz1 = mod(i.z + 1.0, periodZ);

    float n000 = hash13(vec3(i.x,       i.y,       iz0));
    float n100 = hash13(vec3(i.x + 1.0, i.y,       iz0));
    float n010 = hash13(vec3(i.x,       i.y + 1.0, iz0));
    float n110 = hash13(vec3(i.x + 1.0, i.y + 1.0, iz0));

    float n001 = hash13(vec3(i.x,       i.y,       iz1));
    float n101 = hash13(vec3(i.x + 1.0, i.y,       iz1));
    float n011 = hash13(vec3(i.x,       i.y + 1.0, iz1));
    float n111 = hash13(vec3(i.x + 1.0, i.y + 1.0, iz1));

    float nx00 = mix(n000, n100, u.x);
    float nx10 = mix(n010, n110, u.x);
    float nx01 = mix(n001, n101, u.x);
    float nx11 = mix(n011, n111, u.x);

    return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

// Strictly Z-periodic 2D value noise
float cld_pNoise2Z(vec2 xz, float periodZ) {
    vec2 i = floor(xz);
    vec2 f = fract(xz);
    vec2 u = f * f * (3.0 - 2.0 * f);

    float iz0 = mod(i.y, periodZ);
    float iz1 = mod(i.y + 1.0, periodZ);

    float a = hash13(vec3(i.x,       3.0, iz0));
    float b = hash13(vec3(i.x + 1.0, 3.0, iz0));
    float c = hash13(vec3(i.x,       3.0, iz1));
    float d = hash13(vec3(i.x + 1.0, 3.0, iz1));

    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Strictly Z-periodic 2x2x2 3D Parabolic-Dome Worley (plump crisp cauliflower puffs!)
float cld_pWorley3(vec3 p, float periodZ) {
    vec3 base = floor(p - 0.5);
    vec3 fp = p - base;
    float minD2 = 10.0;

    for (int dz = 0; dz <= 1; dz++) {
        float iz = mod(base.z + float(dz), periodZ);
        for (int dy = 0; dy <= 1; dy++) {
            float iy = base.y + float(dy);
            for (int dx = 0; dx <= 1; dx++) {
                float ix = base.x + float(dx);
                vec3 rnd = hash33(vec3(ix, iy, iz));
                vec3 pt = vec3(float(dx), float(dy), float(dz)) + 0.14 + 0.72 * rnd;
                vec3 diff = pt - fp;
                minD2 = min(minD2, dot(diff, diff));
            }
        }
    }
    return clamp(1.0 - minD2 * 1.38, 0.0, 1.0);
}

// Strictly Z-periodic 2x2 2D Parabolic-Dome Worley (broad rolling cumulus banks)
float cld_pWorley2Z(vec2 xz, float periodZ, float seed) {
    vec2 base = floor(xz - 0.5);
    vec2 fp = xz - base;
    float minD2 = 10.0;

    for (int dz = 0; dz <= 1; dz++) {
        float iz = mod(base.y + float(dz), periodZ);
        for (int dx = 0; dx <= 1; dx++) {
            float ix = base.x + float(dx);
            vec2 rnd = hash33(vec3(ix, seed, iz)).xy;
            vec2 pt = vec2(float(dx), float(dz)) + 0.14 + 0.72 * rnd;
            vec2 diff = pt - fp;
            minD2 = min(minD2, dot(diff, diff));
        }
    }
    return clamp(1.0 - minD2 * 1.38, 0.0, 1.0);
}

// ----------------------------------------------------------------------------
// 1. Golden-Hour Sky Gradient, Feathered Cirrus, 3D Upper Cumulus & God Rays
// ----------------------------------------------------------------------------

// Rich golden-hour clear sky gradient: deep sapphire-cerulean zenith -> warm apricot -> glowing gold horizon
vec3 sky_baseGradient(vec3 rd, vec3 sunDir) {
    float y = max(rd.y, 0.0);
    float mu = clamp(dot(rd, sunDir), -1.0, 1.0);

    vec3 zenithCol  = srgbToLinear(vec3(0.095, 0.285, 0.525)); // #184986 deep sapphire-cerulean
    vec3 midSkyCol  = srgbToLinear(vec3(0.240, 0.450, 0.690)); // #3D73B0 luminous cerulean
    vec3 lowSkyCol  = srgbToLinear(vec3(0.640, 0.670, 0.760)); // crisp atmospheric transition
    vec3 horizonCol = srgbToLinear(vec3(0.960, 0.750, 0.500)); // warm golden-apricot horizon
    vec3 sunHorCol  = srgbToLinear(vec3(1.000, 0.920, 0.700)); // incandescent golden-ivory

    float tMid = pow(1.0 - y, 2.1);
    float tLow = pow(1.0 - y, 4.5);
    float tHor = pow(1.0 - y, 7.6);

    vec3 col = mix(zenithCol, midSkyCol, smoothstep(0.0, 0.85, tMid));
    col = mix(col, lowSkyCol, smoothstep(0.20, 0.85, tLow) * 0.38);
    col = mix(col, horizonCol, smoothstep(0.08, 0.96, tHor));

    // Warm golden horizon bloom concentrated around sun azimuth
    float sunAz = pow(max(0.0, mu), 2.8);
    float sunHorMask = pow(1.0 - y, 3.4) * (0.26 + 0.74 * sunAz);
    col = mix(col, sunHorCol, clamp(sunHorMask * 0.92, 0.0, 0.94));

    // Rich multi-scale solar aureole (Cornette-Shanks Mie + blazing warm golden bloom)
    float mie = phaseCornetteShanks(mu, 0.86);
    float wideGlow  = pow(max(0.0, mu), 7.0);
    float medGlow   = pow(max(0.0, mu), 22.0);
    float tightGlow = pow(max(0.0, mu), 85.0);

    vec3 glowAmber = srgbToLinear(vec3(1.00, 0.76, 0.36));
    vec3 glowCore  = srgbToLinear(vec3(1.00, 0.96, 0.82));
    col += glowAmber * (mie * 0.18 + wideGlow * 0.28 + medGlow * 0.78);
    col += glowCore  * (tightGlow * 4.50);

    return col;
}

// High-altitude delicate feathery diagonal cirrus wisps (sweeping upper-center & upper-right)
float sky_cirrusField(vec3 rd) {
    if (rd.y < 0.09) return 0.0;

    vec2 p = rd.xz / (rd.y + 0.22);

    // Sweeping diagonal wind axis from upper-center toward upper-right & mid-right
    const mat2 diagRot = mat2(0.56, 0.83, -0.83, 0.56);
    vec2 q = diagRot * p;

    // Organic wind-shear warp
    vec2 w1 = vec2(
        fbm(q * 0.75 + vec2(1.7, 3.2), 3),
        fbm(q * 0.75 + vec2(5.1, -2.4), 3)
    );
    vec2 qw = q + 0.28 * w1;

    // Anisotropic feathery mare's-tail stretch
    vec2 qs1 = qw * vec2(0.45, 3.60);
    vec2 qs2 = (qw + 0.11 * vec2(fbm(qs1 * 1.2, 2), fbm(qs1 * 1.2 + 3.7, 2))) * vec2(0.72, 6.40);

    float veil   = fbm(qs1 * 1.35 + vec2(2.1, -1.3), 5);
    float fibers = fbm(qs2 * 2.00 + vec2(-3.2, 4.1), 4);
    float micro  = fbm(qs2 * 4.40 + vec2(5.4, -2.2), 3);

    float wisp = smoothstep(-0.02, 0.36, veil * 0.60 + fibers * 0.40);
    float fine = smoothstep(-0.08, 0.32, fibers * 0.62 + micro * 0.38);

    float macroPatch = smoothstep(-0.22, 0.24, fbm(q * 0.52 + vec2(-1.4, 2.2), 3));
    float altMask = smoothstep(0.11, 0.25, rd.y) * (1.0 - smoothstep(0.72, 0.96, rd.y));

    // Prominent sweeping feathery cirrus across upper-center and upper-right sapphire sky
    float sideBias = smoothstep(-0.30, 0.20, rd.x) * 0.80 + 0.20;
    return clamp(wisp * (0.48 + 0.52 * fine) * macroPatch * altMask * sideBias * 1.35, 0.0, 1.0);
}

// Ray-sphere distance from camera at (0, SKY_EARTH_R, 0) to curved sky shell of radius R
float sky_shellHit(vec3 rd, float R) {
    float b = SKY_EARTH_R * rd.y;
    float c = SKY_EARTH_R * SKY_EARTH_R - R * R;
    float disc = max(0.0, b * b - c);
    return -b + sqrt(disc);
}

// Shared macro cloud composition envelope + sun gap (leaves generous sapphire zenith & upper-right sky!)
void sky_upperEnvelope(vec3 dir, vec3 sunDir, out float envelope, out float carve, out float turretBoost) {
    vec3 sunRight = normalize(cross(vec3(0.0, 1.0, 0.0), sunDir));
    vec3 sunUp    = cross(sunDir, sunRight);
    vec2 sunRel   = vec2(dot(dir, sunRight), dot(dir, sunUp));

    // 1. Cohesive, dramatic hero cumulus bank hovering ABOVE & sweeping wide to the right of sun
    //    (Leaves wide-open deep sapphire zenith & upper-right sky for sweeping feathery cirrus!)
    vec2 h1 = (sunRel - vec2(0.16, 0.140)) / vec2(0.40, 0.088);
    vec2 h2 = (sunRel - vec2(-0.06, 0.125)) / vec2(0.24, 0.068);
    vec2 h3 = (sunRel - vec2(0.48, 0.075)) / vec2(0.28, 0.056);
    float heroMask = exp(-dot(h1, h1) * 1.35) * 1.16
                   + exp(-dot(h2, h2) * 1.45) * 0.78
                   + exp(-dot(h3, h3) * 1.45) * 0.74;

    // 2. Left flanking cumulus shelf beside the sun
    vec2 leftD = (sunRel - vec2(-0.36, 0.032)) / vec2(0.30, 0.058);
    float leftMask = exp(-dot(leftD, leftD) * 1.35) * 0.94;

    // 3. Stratified receding cloud bands across mid-right & lower-right horizon
    vec2 b1 = (sunRel - vec2(0.58, 0.012)) / vec2(0.46, 0.044);
    vec2 b2 = (sunRel - vec2(0.46, -0.058)) / vec2(0.56, 0.032);
    vec2 b3 = (sunRel - vec2(-0.42, -0.050)) / vec2(0.38, 0.030);
    float bandMask = (exp(-dot(b1, b1) * 1.30)
                    + 0.85 * exp(-dot(b2, b2) * 1.35)
                    + 0.65 * exp(-dot(b3, b3) * 1.40)) * 0.86;

    // 4. Delicate scattered sunlit cumulus cloudlets ONLY in upper-left & top-left sky
    //    (Upper-right stays wide open sapphire sky with feathery cirrus!)
    vec2 pSky = dir.xz / (max(dir.y, 0.02) + 0.14);
    float puffW = sky_worley2(pSky * 3.10 + vec2(1.4, -2.3), 19.0);
    float puffN = fbm(pSky * 3.00 + vec2(-3.1, 2.2), 3);
    float puffField = smoothstep(0.50, 0.80, puffW * 0.62 + (puffN + 0.45) * 0.42);
    float puffRegion = (1.0 - smoothstep(-0.08, 0.22, sunRel.x))
                     * smoothstep(0.28, 0.38, dir.y)
                     * (1.0 - smoothstep(0.54, 0.72, dir.y));
    float highPuffs = puffField * puffRegion * 0.62;

    envelope = clamp(heroMask + leftMask + bandMask + highPuffs, 0.0, 1.30);
    turretBoost = clamp(heroMask * 0.92 + leftMask * 0.55 + highPuffs * 0.40, 0.0, 1.0);

    // Open golden gap RIGHT AT & BELOW the sun so the sun blazes cleanly through
    vec2 gapD = (sunRel - vec2(0.0, -0.020)) / vec2(0.112, 0.066);
    float gapBase = exp(-dot(gapD, gapD) * 1.55);
    float gapScallop = fbm(sunRel * 30.0 + vec2(1.7, -2.3), 3);
    carve = gapBase * clamp(0.95 + 0.62 * gapScallop, 0.0, 1.50);
}

// True 3D Volumetric Upper Cumulus Density inside the curved sky shell
// BOTH bottom AND top surfaces are deeply sculpted with 3D spherical Worley cauliflower turrets!
float sky_upperDensity3D(vec3 pos, float hFrac, vec3 dir, vec3 sunDir) {
    if (hFrac <= 0.005 || hFrac >= 0.995) return 0.0;

    float envelope, carve, turretBoost;
    sky_upperEnvelope(dir, sunDir, envelope, carve, turretBoost);
    if (envelope < 0.06) return 0.0;

    // 3D cloud-space coordinates scaled for crisp multi-scale cumulus turrets
    vec3 q = pos * 0.095;

    // Organic wind-curl warp
    vec2 warp = vec2(
        fbm(q.xz * 0.48 + vec2(2.3, 1.1), 2),
        fbm(q.xz * 0.48 + vec2(-1.7, 3.8), 2)
    );
    q.xz += warp * 0.48;

    // 4 octaves of crisp Parabolic-Dome Worley + fine ruffled FBM
    float w0 = sky_worley3(q * 0.75 + vec3(0.4, 0.2, 0.9));  // major cumulus billows
    float w1 = sky_worley3(q * 1.70 + vec3(-2.1, 1.3, 1.7)); // cauliflower turrets
    float w2 = sky_worley3(q * 3.80 + vec3(3.7, -2.4, 0.5)); // crisp ruffled puffs
    float fFine = fbm(q.xz * 7.80 + vec2(q.y * 3.1 - 1.2, -q.y * 2.7 - 3.1), 3);
    float f01 = clamp(fFine + 0.5, 0.0, 1.0);

    float billow = 0.40 * w0 + 0.32 * w1 + 0.20 * w2 + 0.08 * f01;

    // Internal sky-gap breakup so hero bank has crisp sunlit crevices & separated turrets
    float breakup = fbm(q.xz * 0.38 + vec2(-4.2, 1.9), 3);

    // Sculpted 3D vertical profile:
    // UNDULATING hanging cauliflower bottom (NOT a flat slab!) + towering domed tops!
    float botLimit = 0.04 + 0.26 * (1.0 - w0) + 0.14 * (1.0 - w1);
    float topLimit = clamp(0.30 + 0.66 * turretBoost * (0.35 + 0.75 * w0), 0.28, 0.96);
    float vertProfile = smoothstep(botLimit - 0.06, botLimit + 0.14, hFrac)
                      * (1.0 - smoothstep(topLimit - 0.20, topLimit + 0.08, hFrac));
    if (vertProfile <= 0.001) return 0.0;

    float baseCov = envelope * 0.80 + billow * 0.74 + breakup * 0.28 - 0.66 - carve * 1.10;
    float d = baseCov * vertProfile;

    // Full-volume crisp cauliflower erosion (bottom, sides, AND top!)
    float erode = (1.0 - (0.48 * w1 + 0.36 * w2 + 0.16 * f01)) * 0.34;
    d -= erode;

    float altFade = smoothstep(0.008, 0.045, dir.y);
    return clamp(smoothstep(0.005, 0.32, d) * altFade, 0.0, 1.0);
}

// Fast 2D height-integrated upper cloud occluder for high-contrast crepuscular god rays
float sky_rayOccluder(vec3 dir, vec3 sunDir) {
    if (dir.y < 0.005) return 0.0;

    float envelope, carve, turretBoost;
    sky_upperEnvelope(dir, sunDir, envelope, carve, turretBoost);
    if (envelope < 0.06) return 0.0;

    float tMid = sky_shellHit(dir, 0.5 * (SKY_CLD_BOT_R + SKY_CLD_TOP_R));
    vec3 pos = dir * tMid;
    vec3 q = pos * 0.095;

    float w0 = sky_worley2(q.xz * 0.75 + vec2(0.4, 0.9), 13.0);
    float w1 = sky_worley2(q.xz * 1.75 + vec2(-2.1, 1.7), 29.0);
    float breakup = fbm(q.xz * 0.38 + vec2(-4.2, 1.9), 2);
    float billow = 0.58 * w0 + 0.42 * w1;

    float d = envelope * 0.80 + billow * 0.72 + breakup * 0.28 - 0.70 - carve * 1.10;
    return clamp(smoothstep(0.02, 0.28, d), 0.0, 1.0);
}

// Bold, dramatic, high-contrast crepuscular god rays (8-12 distinct golden shafts)
// Streams diagonally UP into the sapphire sky AND diagonally DOWN across the horizon & cloud sea!
vec3 sky_crepuscularRays(vec3 rd, vec3 sunDir, float localCloudTrans) {
    float mu = dot(rd, sunDir);
    if (mu < 0.16) return vec3(0.0);

    float ang = acos(clamp(mu, -1.0, 1.0));

    vec3 sunRight = normalize(cross(vec3(0.0, 1.0, 0.0), sunDir));
    vec3 sunUp    = cross(sunDir, sunRight);
    vec2 sunRel   = vec2(dot(rd, sunRight), dot(rd, sunUp));
    float theta   = atan(sunRel.y, sunRel.x);

    // 24 radial occlusion samples along the arc from sunDir toward rd
    #if QUALITY <= 1
    const int RAY_STEPS = 12;
#else
    const int RAY_STEPS = 24;
#endif
    float accum = 0.0;
    float wSum  = 0.0;

    for (int i = 1; i <= RAY_STEPS; i++) {
        float frac = float(i) / float(RAY_STEPS + 1);
        float t = mix(0.03, 0.92, pow(frac, 1.30));
        vec3 sDir = normalize(mix(sunDir, rd, t));
        float occ = sky_rayOccluder(sDir, sunDir);
        float w = 1.0 - frac * 0.42;
        accum += exp(-occ * 6.8) * w;
        wSum += w;
    }

    float shaftTrans = accum / max(wSum, 0.001);

    // Sample crisp cloud-edge scallops on a ring right around the sun gap
    vec2 rayUnit = normalize(sunRel + vec2(1e-5, 0.0));
    vec3 ringDir = normalize(sunDir + (sunRight * rayUnit.x + sunUp * rayUnit.y) * 0.130);
    float ringOcc = sky_rayOccluder(ringDir, sunDir);

    // Organic, non-uniform bold sunbeams (8-12 distinct bright warm shafts + crisp dark lanes)
    float angLow  = fbm(vec2(cos(theta) * 3.4 + 1.4, sin(theta) * 3.4 - 0.9), 3);
    float angMid  = fbm(vec2(cos(theta) * 7.2 - 2.1, sin(theta) * 7.2 + 3.2), 2);
    float beamPattern = smoothstep(-0.14, 0.30, angLow * 0.72 + angMid * 0.42);
    beamPattern = pow(beamPattern, 1.40);

    float ringTrans = exp(-ringOcc * 3.4);
    float shafts = shaftTrans * mix(0.18, 1.0, beamPattern) * mix(0.42, 1.0, ringTrans);

    // High-contrast threshold so dark shadow lanes stay dramatic between bright golden beams!
    shafts = smoothstep(0.05, 0.74, shafts);

    // Dramatic beams diagonally DOWN across the horizon/cloud-sea AND UP into the blue sky
    float downBoost = 0.88 + 0.88 * (1.0 - smoothstep(-0.20, 0.14, sunRel.y));
    float upBoost   = 0.78 + 0.78 * smoothstep(0.02, 0.38, sunRel.y);
    float dirGain   = (sunRel.y < 0.0) ? downBoost : upBoost;

    float radialDecay = exp(-ang * 1.95) * (1.0 - smoothstep(0.02, 0.96, ang));
    float coreFade    = smoothstep(0.005, 0.030, ang);

    // Rays shine brightly through cloud gaps and open sky, softly peeking across dark bellies
    float cloudMask = mix(0.32, 1.0, localCloudTrans);

    vec3 rayGold  = srgbToLinear(vec3(1.00, 0.79, 0.38));
    vec3 rayIvory = srgbToLinear(vec3(1.00, 0.94, 0.74));
    vec3 rayCol   = mix(rayGold, rayIvory, exp(-ang * 4.5) * 0.65);

    return rayCol * (shafts * radialDecay * dirGain * coreFade * cloudMask * 2.65);
}

// Exported Function 1: Full Sky, Cirrus, Sun Disk, 3D Volumetric Upper Cumulus & God Rays
vec3 renderSkyAndUpperClouds(vec3 rd, vec3 sunDir, float pixelAngle) {
    vec3 col = sky_baseGradient(rd, sunDir);
    float mu = clamp(dot(rd, sunDir), -1.0, 1.0);

    // 1. Blazing incandescent sun disk with limb darkening
    vec3 sunCol = srgbToLinear(vec3(1.00, 0.96, 0.82)) * 68.0;
    vec3 disk = sunDisk(rd, sunDir, 0.016, pixelAngle);
    col += sunCol * disk;

    // 2. High-altitude delicate feathery diagonal cirrus filaments
    float cirrus = (rd.y > 0.002) ? sky_cirrusField(rd) : 0.0;
    if (cirrus > 0.001) {
        vec3 cirCool = srgbToLinear(vec3(0.86, 0.92, 1.00));
        vec3 cirWarm = srgbToLinear(vec3(1.00, 0.91, 0.76));
        vec3 cirCol  = mix(cirCool, cirWarm, pow(max(0.0, mu), 2.2) * 0.56 + 0.18);
        float cirGlow = 1.15 + 0.90 * pow(max(0.0, mu), 5.0);
        col = mix(col, cirCol * cirGlow, clamp(cirrus * 0.76, 0.0, 0.85));
    }

    // 3. True 3D Volumetric Upper Cumulus Deck (44 smooth zero-slice steps!)
    float cloudTrans = 1.0;
    if (rd.y > 0.008) {
        float tBot = sky_shellHit(rd, SKY_CLD_BOT_R);
        float tTop = sky_shellHit(rd, SKY_CLD_TOP_R);

        float envCheck, carveCheck, turbCheck;
        sky_upperEnvelope(rd, sunDir, envCheck, carveCheck, turbCheck);

        if (envCheck > 0.06 && tTop > tBot) {
            #if QUALITY <= 1
            const int SKY_STEPS = 20;
#else
            const int SKY_STEPS = 44;
#endif
            float dt = (tTop - tBot) / float(SKY_STEPS);

            float phaseMain = phaseDualHG(mu, 0.84, -0.22, 0.80);
            float phaseWide = phaseDualHG(mu, 0.36, -0.10, 0.65);

            // Deep cool slate-indigo shadow bellies (#2D374E -> #4A546E)
            // Contrasting dramatically against blazing incandescent gold-white silver linings!
            vec3 bellyDeep = srgbToLinear(vec3(0.180, 0.225, 0.345)) * 1.10;
            vec3 bellyMid  = srgbToLinear(vec3(0.310, 0.365, 0.505)) * 1.25;
            vec3 topSkyAmb = srgbToLinear(vec3(0.390, 0.520, 0.750)) * 1.15;
            vec3 sunGold   = srgbToLinear(vec3(1.000, 0.840, 0.480)) * 6.8;
            vec3 rimIncand = vec3(6.8, 4.6, 2.3); // Blazing incandescent gold-white silver lining!

            vec3 rad = vec3(0.0);
            vec3 tr3 = vec3(1.0);
            float t = tBot + dt * 0.5;

            for (int i = 0; i < SKY_STEPS; i++) {
                if (tr3.x < 0.012) break;

                vec3 pos = rd * t;
                vec3 earthPos = pos + vec3(0.0, SKY_EARTH_R, 0.0);
                float rPos = length(earthPos);
                float hFrac = (rPos - SKY_CLD_BOT_R) / (SKY_CLD_TOP_R - SKY_CLD_BOT_R);

                float d = sky_upperDensity3D(pos, hFrac, rd, sunDir);
                if (d > 0.002) {
                    // 4-tap 3D directional shadow march (register-clean, zero local array spill, reuses tap 0 for lobeRelief!)
                    float tau = 0.0;
                    float dRel = 0.0;
                    const float invThick = 1.0 / (SKY_CLD_TOP_R - SKY_CLD_BOT_R);
                    for (int s = 0; s < 4; s++) {
                        float stepDist = (s == 0) ? 0.90 : ((s == 1) ? 2.6 : ((s == 2) ? 5.8 : 11.5));
                        vec3 sp = pos + sunDir * stepDist;
                        float shFrac = (length(sp + vec3(0.0, SKY_EARTH_R, 0.0)) - SKY_CLD_BOT_R) * invThick;
                        if (shFrac > 0.0 && shFrac < 1.0) {
                            float sd = sky_upperDensity3D(sp, shFrac, normalize(sp), sunDir);
                            if (s == 0) dRel = sd;
                            tau += sd * (stepDist * 0.15);
                        }
                    }
                    float lobeRelief = clamp((d - dRel) * 2.5, 0.0, 1.0);

                    // Beer-Lambert + Beer-Powder multiple scattering
                    float powder = 0.28 + 0.72 * beerPowder(tau * 1.10);
                    float direct = exp(-tau * 1.48) * powder;
                    float multi  = 0.28 * exp(-tau * 0.34);

                    // Blazing incandescent silver lining on thin sun-facing rims & ruffled turret edges!
                    float rimThin   = exp(-tau * 1.90) * (1.0 - smoothstep(0.14, 0.78, d));
                    float silverRim = (rimThin + lobeRelief * 0.55 * exp(-tau * 1.4))
                                    * (0.45 + 3.40 * pow(max(0.0, mu), 3.4));
                    float topCrest  = smoothstep(0.38, 0.90, hFrac) * exp(-tau * 1.05) * 0.75;

                    // Cool slate-indigo underside transitioning to cerulean-lit upper flanks
                    vec3 amb = mix(bellyDeep, bellyMid, smoothstep(0.08, 0.55, hFrac));
                    amb = mix(amb, topSkyAmb, smoothstep(0.45, 0.95, hFrac) * 0.68);
                    amb += srgbToLinear(vec3(0.40, 0.48, 0.66)) * lobeRelief * 0.32;
                    // Subtle warm golden horizon bounce on lowest cloud bellies near sun
                    float warmBounce = (1.0 - smoothstep(0.02, 0.24, rd.y)) * 0.32 + pow(max(0.0, mu), 3.5) * 0.16;
                    amb += srgbToLinear(vec3(0.84, 0.62, 0.40)) * warmBounce * (1.0 - hFrac * 0.60) * 0.28;

                    vec3 scatter = amb
                        + sunGold * (direct * phaseMain * 2.40 + multi * phaseWide * 0.95 + topCrest + lobeRelief * 0.42 * exp(-tau * 1.1))
                        + rimIncand * (silverRim * 1.25);

                    float sigmaT = d * 0.42;
                    volumeStep(rad, tr3, vec3(sigmaT), scatter * sigmaT, dt);
                }

                t += dt;
            }

            cloudTrans = tr3.x;
            float cloudAlpha = 1.0 - cloudTrans;
            if (cloudAlpha > 0.001) {
                vec3 cloudCol = rad / max(cloudAlpha, 0.0001);
                float horHaze = 1.0 - smoothstep(0.008, 0.115, rd.y);
                vec3 horTint = mix(
                    srgbToLinear(vec3(0.95, 0.76, 0.52)),
                    srgbToLinear(vec3(1.00, 0.91, 0.69)),
                    pow(max(0.0, mu), 3.0)
                );
                cloudCol = mix(cloudCol, horTint * 1.06, horHaze * 0.68);
                col = cloudCol * cloudAlpha + col * cloudTrans;
            }
        }
    }

    // 4. Bold, high-contrast crepuscular god rays bursting from the cloud gaps
    vec3 rays = sky_crepuscularRays(rd, sunDir, cloudTrans);
    col += rays;

    return col;
}

// ----------------------------------------------------------------------------
// 2. Vast 3D Volumetric Sea of Clouds Below the Bridge (Periodic in Z = 48.0)
// ----------------------------------------------------------------------------

// Multi-scale crisp parabolic-dome cauliflower cumulus detail (strictly periodic over Z = 48.0)
// Coprime Z lattice periods: 7, 13, 23, 37, 47 -> zero longitudinal repetition!
float cld_cumulusDetail3D(vec3 p) {
    // 7 cells per 48u (~6.85u) plump bulbous cumulus domes
    float w0 = cld_pWorley3(p * (7.0 / CLD_LOOP_LEN) + vec3(1.2, 0.4, 0.8), 7.0);
    // 13 cells per 48u (~3.69u) sculpted cauliflower turrets
    float w1 = cld_pWorley3(p * (13.0 / CLD_LOOP_LEN) + vec3(3.1, -1.7, 2.3), 13.0);
    // 23 cells per 48u (~2.09u) crisp ruffled cloud puffs
    float w2 = cld_pWorley3(p * (23.0 / CLD_LOOP_LEN) + vec3(-2.4, 4.1, 1.1), 23.0);
    // 37 & 47 cells per 48u (~1.3u & 1.0u) crisp photographic micro-billow erosion
    float n3 = cld_pNoise3(p * (37.0 / CLD_LOOP_LEN) + vec3(5.3, -3.2, 4.7), 37.0);
    float n4 = cld_pNoise3(p * (47.0 / CLD_LOOP_LEN) + vec3(-4.1, 2.6, -1.9), 47.0);

    return 0.38 * w0 + 0.28 * w1 + 0.19 * w2 + 0.09 * n3 + 0.06 * n4;
}

// Grand sweeping cumulus mound & deep valley heightfield (coprime Z periods: 2, 3, 5, 7, 11)
float cld_macroHeight(vec2 xz) {
    // Broad organic periodic domain warp (2 cells per 48 units)
    vec2 warp = vec2(
        cld_pNoise2Z(xz * (2.0 / CLD_LOOP_LEN) + vec2(1.7, 0.4), 2.0) - 0.5,
        cld_pNoise2Z(xz * (2.0 / CLD_LOOP_LEN) + vec2(-4.3, 1.8), 2.0) - 0.5
    );
    vec2 p = xz + warp * 8.5;

    // Grand sweeping macro banks (2 & 3 cells/48u) + medium cumulus clusters (5, 7, 11)
    float swell = cld_pNoise2Z(p * (2.0 / CLD_LOOP_LEN) + vec2(2.1, 0.7), 2.0);
    float w0 = cld_pWorley2Z(p * (3.0 / CLD_LOOP_LEN) + vec2(0.4, 0.2), 3.0, 11.0);
    float w1 = cld_pWorley2Z(p * (5.0 / CLD_LOOP_LEN) + vec2(3.7, 1.9), 5.0, 23.0);
    float w2 = cld_pWorley2Z(p * (7.0 / CLD_LOOP_LEN) + vec2(-2.1, 4.3), 7.0, 37.0);
    float w3 = cld_pWorley2Z(p * (11.0 / CLD_LOOP_LEN) + vec2(5.2, -1.4), 11.0, 53.0);

    float h = 0.24 * swell + 0.32 * w0 + 0.22 * w1 + 0.14 * w2 + 0.08 * w3;

    // Dramatic S-curve: broad plump sunlit mounds separated by deep shadowed valleys!
    return clamp(smoothstep(0.14, 0.80, h), 0.0, 1.0);
}

// Evaluates crisp plump cauliflower cumulus density at world position p
float cld_seaDensity(vec3 p) {
    float h = (p.y - CLD_SEA_BOT) / (CLD_SEA_TOP - CLD_SEA_BOT);
    if (h <= 0.0) return 1.0;
    if (h >= 1.0) return 0.0;

    // Dramatic height range: deep shadowy valleys (0.10) vs towering sunlit crests (0.95)
    float macro = cld_macroHeight(p.xz);
    float topH = mix(0.10, 0.95, macro);

    // Fast empty-air rejection above the mound crest
    if (h > topH + 0.13) return 0.0;

    float base = 1.0 - smoothstep(topH - 0.38, topH + 0.08, h);
    if (base <= 0.001) return 0.0;

    float detail = cld_cumulusDetail3D(p);

    // Crisp multi-scale cauliflower billow carving on tops & flanks!
    float erodeWeight = smoothstep(0.05, 0.48, h);
    float d = base - erodeWeight * (1.0 - detail) * 0.84;

    // Sculpted billowing cauliflower turrets crowning the cloud crests
    float crestMask = smoothstep(topH - 0.26, topH + 0.02, h) * (1.0 - smoothstep(topH, topH + 0.13, h));
    d += smoothstep(0.24, 0.72, detail) * crestMask * 0.40;

    return clamp(smoothstep(0.03, 0.30, d), 0.0, 1.0);
}

// 5-tap directional optical depth toward sunDir for deep, crisp self-shadowing
float cld_sunOpticalDepth(vec3 p, vec3 sunDir) {
    float occ = 0.0;
    occ += cld_seaDensity(p + sunDir * 0.35) * 0.58;
    occ += cld_seaDensity(p + sunDir * 1.00) * 1.02;
    occ += cld_seaDensity(p + sunDir * 2.35) * 1.65;
    occ += cld_seaDensity(p + sunDir * 5.20) * 2.35;
    occ += cld_seaDensity(p + sunDir * 10.5) * 2.90;
    return occ;
}

// Exported Function 3: Golden-Hour Aerial Perspective
vec3 applyAerialPerspective(vec3 col, float t, vec3 rd, vec3 sunDir) {
    float mu = clamp(dot(rd, sunDir), -1.0, 1.0);

    float dEff = max(t - 16.0, 0.0);
    float heightFactor = exp(-max(rd.y, 0.0) * 4.5);
    float fogAmount = 1.0 - exp(-dEff * (0.0032 + 0.0046 * heightFactor));
    fogAmount = clamp(fogAmount, 0.0, 0.97);

    vec3 hazeCool = srgbToLinear(vec3(0.46, 0.53, 0.70));
    vec3 hazeWarm = srgbToLinear(vec3(0.955, 0.745, 0.500));
    vec3 hazeSun  = srgbToLinear(vec3(1.000, 0.915, 0.690));

    vec3 fogCol = mix(hazeCool, hazeWarm, smoothstep(-0.22, 0.68, mu));
    fogCol += hazeSun * pow(max(0.0, mu), 4.8) * 0.85;

    return mix(col, fogCol, fogAmount);
}

// Exported Function 2: Volumetric 3D Cloud Sea Raymarcher
// Composites cleanly over existing `col` and updates `trans`:
//   col   = cloudRadiance + cloudTransmittance * col;
//   trans *= cloudTransmittance;
void marchCloudSea(
    vec3 ro,
    vec3 rd,
    float tStart,
    float tMax,
    vec3 sunDir,
    vec2 fragCoord,
    inout vec3 col,
    inout float trans
) {
    float tSlabMin = 0.0;
    float tSlabMax = CLD_MAX_DIST;

    if (abs(rd.y) < 1e-4) {
        if (ro.y > CLD_SEA_TOP || ro.y < CLD_SEA_BOT) return;
    } else {
        float t1 = (CLD_SEA_TOP - ro.y) / rd.y;
        float t2 = (CLD_SEA_BOT - ro.y) / rd.y;
        tSlabMin = min(t1, t2);
        tSlabMax = max(t1, t2);
    }

    float tLo = max(tStart, tSlabMin);
    float tHi = min(tMax, min(tSlabMax, CLD_MAX_DIST));
    if (tLo >= tHi) return;

    float mu = clamp(dot(rd, sunDir), -1.0, 1.0);
    float phaseMain  = phaseDualHG(mu, 0.78, -0.24, 0.78);
    float phaseMulti = phaseDualHG(mu, 0.34, -0.10, 0.65);

    // High-contrast cinema golden-hour cloud sea palette (matches reference!):
    // Blazing warm golden-ivory crests (#FFF0CC) + warm apricot-gold midtones
    // vs deep cool lavender-slate shadowed troughs (#3F4766)!
    vec3 sunCrestCol  = srgbToLinear(vec3(1.00, 0.91, 0.70)) * 9.2;  // blazing warm golden-ivory crest
    vec3 sunMidCol    = srgbToLinear(vec3(0.98, 0.71, 0.39)) * 2.55; // rich warm apricot-gold midtone
    vec3 skyTopAmb    = srgbToLinear(vec3(0.38, 0.46, 0.68)) * 0.62; // cool cerulean sky fill
    vec3 troughCol    = srgbToLinear(vec3(0.15, 0.18, 0.32)) * 0.46; // deep cool lavender-slate trough
    vec3 warmBounce   = srgbToLinear(vec3(0.95, 0.66, 0.38)) * 0.24;

    float jitter = interleavedGradientNoise(floor(fragCoord));

    vec3 rad = vec3(0.0);
    vec3 tr3 = vec3(1.0);
    float tWeighted = 0.0;
    float wSum = 0.0;

    float t = tLo + jitter * max(0.09, 0.007 * tLo);
    #if QUALITY <= 1
    const int MAX_STEPS = 54;
#else
    const int MAX_STEPS = 120;
#endif

    for (int i = 0; i < MAX_STEPS; i++) {
        if (t >= tHi || tr3.x < 0.010) break;

        // Silky-smooth fine foreground steps, expanding cleanly with distance
        #if QUALITY <= 1
        float ds = max(0.24, 0.0260 * t);
#else
        float ds = max(0.11, 0.0130 * t);
#endif
        if (t + ds > tHi) {
            ds = tHi - t;
        }

        vec3 p = ro + rd * (t + 0.5 * ds);
        float d = cld_seaDensity(p);

        if (d > 0.002) {
            float sigmaT = d * 2.05;
            float tau = cld_sunOpticalDepth(p, sunDir) * 1.48;
            float h = clamp((p.y - CLD_SEA_BOT) / (CLD_SEA_TOP - CLD_SEA_BOT), 0.0, 1.0);

            // Crisp micro-relief gradient along sunDir for photographic cauliflower puff modeling
            float dSun = cld_seaDensity(p + sunDir * 0.24);
            float microRelief = clamp((d - dSun) * 2.8, 0.0, 1.0);

            // Beer-Lambert + Beer-Powder + multi-scattering octave approximation
            float powder = 0.24 + 0.76 * beerPowder(tau * 1.15);
            float direct = exp(-tau * 1.65) * powder;
            float multi1 = 0.30 * exp(-tau * 0.42);
            float multi2 = 0.09 * exp(-tau * 0.12);

            // Deep cool lavender-slate shadowed valleys vs sky-lit crests
            float hCurve = smoothstep(0.12, 0.88, h);
            vec3 amb = mix(troughCol, skyTopAmb, hCurve);
            amb += warmBounce * (0.18 + 0.82 * pow(max(0.0, mu), 2.8)) * hCurve;

            // Blazing golden-ivory sunlit tops + warm apricot-gold midtones + crisp cauliflower rim
            float crestRim = microRelief * exp(-tau * 1.35) * (0.45 + 0.90 * hCurve);
            vec3 scatter = amb
                + sunCrestCol * (direct * phaseMain * 2.30 + crestRim * 0.72)
                + sunMidCol   * (multi1 * phaseMulti + multi2 * 0.45);

            float prevTr = tr3.x;
            volumeStep(rad, tr3, vec3(sigmaT), scatter * sigmaT, ds);
            float stepOp = prevTr - tr3.x;
            tWeighted += (t + 0.5 * ds) * stepOp;
            wSum += stepOp;
        } else {
            // Empty-space acceleration above cloud valleys
            ds *= 1.60;
        }

        t += ds;
    }

    float cloudTr = tr3.x;
    float cloudAlpha = 1.0 - cloudTr;

    if (cloudAlpha > 0.001) {
        float tEff = tWeighted / max(wSum, 0.0001);
        vec3 cloudSurfaceCol = rad / max(cloudAlpha, 0.0001);
        cloudSurfaceCol = applyAerialPerspective(cloudSurfaceCol, tEff, rd, sunDir);
        // Smooth horizon distance fade so distant cloud sea melts seamlessly into golden sky!
        float horFade = 1.0 - smoothstep(CLD_MAX_DIST * 0.56, CLD_MAX_DIST * 0.96, tEff);
        cloudAlpha *= horFade;
        cloudTr = 1.0 - cloudAlpha;
        rad = cloudSurfaceCol * cloudAlpha;
    }

    col = rad + cloudTr * col;
    trans *= cloudTr;
}

// ----------------------------------------------------------------------------
// Standalone Showcase: Wide 16:9 Golden-Hour Vista

// --- DRAGON ANATOMY MODULES (HEAD, BODY/TAIL, LIMBS, WINGS) ---

// --- Math & CSG Helpers (dh_ prefixed for zero collision) ---

float dh_smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / max(k, 1e-5);
    return min(a, b) - h * h * k * 0.25;
}

float dh_smax(float a, float b, float k) {
    return -dh_smin(-a, -b, k);
}

vec2 dh_opU(vec2 a, vec2 b) {
    return (a.x < b.x) ? a : b;
}

float dh_sdEllipsoid(vec3 p, vec3 r) {
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return (k0 > 1e-5) ? k0 * (k0 - 1.0) / max(k1, 1e-5) : -min(r.x, min(r.y, r.z));
}

vec2 dh_sdTaperedCapsule(vec3 p, vec3 a, vec3 b, float ra, float rb) {
    vec3 pa = p - a;
    vec3 ba = b - a;
    float baba = max(dot(ba, ba), 1e-6);
    float t = clamp(dot(pa, ba) / baba, 0.0, 1.0);
    float r = mix(ra, rb, t);
    return vec2(length(pa - ba * t) - r, t);
}

// Exact 3D Quadratic Bezier distance returning vec2(dist, t in [0,1])
vec2 dh_sdQuadBezier(vec3 pos, vec3 A, vec3 B, vec3 C) {
    vec3 a = B - A;
    vec3 b = A - 2.0 * B + C;
    vec3 c = a * 2.0;
    vec3 d = A - pos;

    float bb = dot(b, b);
    if (bb < 1e-7) {
        vec3 pa = pos - A;
        vec3 ba = C - A;
        float t = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
        return vec2(length(pa - ba * t), t);
    }

    float kk = 1.0 / bb;
    float kx = kk * dot(a, b);
    float ky = kk * (2.0 * dot(a, a) + dot(d, b)) / 3.0;
    float kz = kk * dot(d, a);

    float p = ky - kx * kx;
    float p3 = p * p * p;
    float q = kx * (2.0 * kx * kx - 3.0 * ky) + kz;
    float h = q * q + 4.0 * p3;

    float resDist = 1e9;
    float resT = 0.0;

    if (h >= 0.0) {
        h = sqrt(h);
        vec2 x = (vec2(h, -h) - q) * 0.5;
        vec2 uv = sign(x) * pow(max(abs(x), vec2(1e-8)), vec2(1.0 / 3.0));
        float t = clamp(uv.x + uv.y - kx, 0.0, 1.0);
        vec3 qv = d + (c + b * t) * t;
        resDist = length(qv);
        resT = t;
    } else {
        float z = sqrt(max(-p, 1e-8));
        float v = acos(clamp(q / (p * z * 2.0), -1.0, 1.0)) / 3.0;
        float m = cos(v);
        float n = sin(v) * 1.732050808;
        vec3 tv = clamp(vec3(m + m, -n - m, n - m) * z - kx, 0.0, 1.0);

        vec3 q1 = d + (c + b * tv.x) * tv.x;
        float d1 = dot(q1, q1);
        vec3 q2 = d + (c + b * tv.y) * tv.y;
        float d2 = dot(q2, q2);
        vec3 q3 = d + (c + b * tv.z) * tv.z;
        float d3 = dot(q3, q3);

        if (d1 < d2 && d1 < d3) {
            resDist = sqrt(d1);
            resT = tv.x;
        } else if (d2 < d3) {
            resDist = sqrt(d2);
            resT = tv.y;
        } else {
            resDist = sqrt(d3);
            resT = tv.z;
        }
    }
    return vec2(resDist, resT);
}

// Sculpted curved blade-like dragon frill spine (wider organic base, graceful taper, subtle ridge)
vec2 dh_sdFrillBlade(vec3 p, vec3 A, vec3 B, vec3 C, float rBase, float rTip) {
    vec2 bz = dh_sdQuadBezier(p, A, B, C);
    float t = bz.y;
    // Slight oval/blade compression perpendicular to X-Y plane for feathery crest look
    vec3 spinePt = mix(mix(A, B, t), mix(B, C, t), t);
    vec3 rel = p - spinePt;
    // Slight vertical keel/blade flattening
    vec3 scaled = vec3(rel.x * 1.18, rel.y * 0.92, rel.z);
    float dist = length(scaled);
    float r = mix(rBase, rTip, pow(t, 0.72));
    // Subtle organic scale-plate serration near base
    float ridge = 0.0008 * sin(t * 28.0) * (1.0 - t);
    return vec2((dist - r - ridge) * 0.85, t);
}

// Organic staggered hexagonal/diamond dragon facial scales (balanced aspect, zero corduroy)
float dh_hexScale(vec2 uv) {
    vec2 r = vec2(1.0, 1.7320508);
    vec2 h = r * 0.5;
    vec2 a = mod(uv, r) - h;
    vec2 b = mod(uv - h, r) - h;
    vec2 gv = (dot(a, a) < dot(b, b)) ? a : b;
    // Pointed diamond-shield scale facing backward (-X in uv)
    float edge = max(abs(gv.x) * 1.05 + abs(gv.y) * 0.62, abs(gv.y) * 1.15);
    float cell = 1.0 - smoothstep(0.30, 0.50, edge);
    // Subtle imbricated overlap bevel
    float overlap = clamp(0.55 - gv.x * 0.85, 0.0, 1.0);
    return cell * (0.70 + 0.30 * overlap);
}

float dh_scaleRelief(vec3 p) {
    // Smooth cylindrical-triplanar projection along snout/skull with balanced aspect ratio
    float ang = atan(p.y + 0.01, abs(p.x) + 0.03);
    // Scale density: slightly finer near snout tip, larger plates on skull/cheeks
    float scaleFreq = mix(24.0, 34.0, smoothstep(0.05, 0.45, p.z));
    vec2 uvSide = vec2(p.z * scaleFreq, ang * 7.5 + p.y * 14.0);
    vec2 uvTop  = vec2(p.z * scaleFreq, p.x * scaleFreq * 0.95);
    float topW = smoothstep(0.02, 0.075, p.y) * (1.0 - smoothstep(0.04, 0.11, abs(p.x)));
    float sSide = dh_hexScale(uvSide);
    float sTop  = dh_hexScale(uvTop);
    return mix(sSide, sTop, topW * 0.7);
}

// --- Twin Sweeping S-Curved Ringed Horns (MAT = 3.0) ---
float dh_sdHorns(vec3 q, out float hornT) {
    // Segment 1: emerges from upper-rear skull behind brow, sweeps up, back, and outward
    vec3 A1 = vec3(0.068, 0.122, -0.020);
    vec3 B1 = vec3(0.155, 0.258, -0.195);
    vec3 C1 = vec3(0.215, 0.292, -0.355);

    // Segment 2: tangent-continuous sweep back & graceful upward hook at needle-sharp tip
    vec3 A2 = C1;
    vec3 B2 = vec3(0.260, 0.318, -0.475);
    vec3 C2 = vec3(0.238, 0.448, -0.548);

    vec2 b1 = dh_sdQuadBezier(q, A1, B1, C1);
    vec2 b2 = dh_sdQuadBezier(q, A2, B2, C2);

    float t1 = b1.y * 0.52;
    float t2 = 0.52 + b2.y * 0.48;

    float r1 = mix(0.048, 0.004, pow(t1, 0.78));
    float r2 = mix(0.048, 0.004, pow(t2, 0.78));
    float d1 = b1.x - r1;
    float d2 = b2.x - r2;

    float d;
    vec3 spinePt;
    if (d1 < d2) {
        d = d1;
        hornT = t1;
        spinePt = mix(mix(A1, B1, b1.y), mix(B1, C1, b1.y), b1.y);
    } else {
        d = d2;
        hornT = t2;
        spinePt = mix(mix(A2, B2, b2.y), mix(B2, C2, b2.y), b2.y);
    }

    // Subtle organic root collar
    d -= 0.006 * exp(-hornT * 20.0);

    // Tight, crisp sculptural keratin growth rings (proportional to horn radius!)
    float curR = mix(0.048, 0.004, pow(hornT, 0.78));
    float ringEnv = smoothstep(0.04, 0.13, hornT) * (1.0 - smoothstep(0.76, 0.96, hornT));
    float phase = hornT * 112.0;
    // Asymmetric stepped keratin ring profile
    float ringWave = sin(phase) + 0.34 * sin(phase * 2.0 + 0.5);
    float rings = ringWave * (0.0022 * (0.38 + 0.62 * curR / 0.048)) * ringEnv;
    d -= rings;

    // Subtle longitudinal keratin fluting
    vec3 rel = q - spinePt;
    float ang = atan(rel.y, rel.x + 1e-5);
    float flute = 0.0012 * sin(ang * 7.0) * smoothstep(0.05, 0.18, hornT) * (1.0 - hornT * 0.65);
    d -= flute;

    return d * 0.82;
}

// --- Swept-Back Crown, Temple, Cheek & Jawline Feathered-Crest Frills ---
vec2 dh_sdFrills(vec3 q) {
    float dBest = 1e6;
    float tBest = 0.0;

    // Layered sweeping fan of 8 curved blade-spines (cohesive feathery silhouette!)
    // 1. Upper temple crest (tucked gracefully under horn base)
    vec2 s1 = dh_sdFrillBlade(q, vec3(0.092, 0.118, -0.040), vec3(0.165, 0.175, -0.175), vec3(0.215, 0.232, -0.295), 0.025, 0.0020);
    if (s1.x < dBest) { dBest = s1.x; tBest = s1.y; }

    // 2. High cheek/temple hero blade
    vec2 s2 = dh_sdFrillBlade(q, vec3(0.108, 0.088, -0.032), vec3(0.192, 0.132, -0.172), vec3(0.252, 0.168, -0.295), 0.027, 0.0020);
    if (s2.x < dBest) { dBest = s2.x; tBest = s2.y; }

    // 3. Mid-cheek broadest sunburst blade
    vec2 s3 = dh_sdFrillBlade(q, vec3(0.115, 0.048, -0.025), vec3(0.205, 0.072, -0.168), vec3(0.268, 0.088, -0.290), 0.028, 0.0020);
    if (s3.x < dBest) { dBest = s3.x; tBest = s3.y; }

    // 4. Lower-cheek blade
    vec2 s4 = dh_sdFrillBlade(q, vec3(0.112, 0.008, -0.025), vec3(0.190, 0.008, -0.158), vec3(0.246, 0.002, -0.270), 0.026, 0.0020);
    if (s4.x < dBest) { dBest = s4.x; tBest = s4.y; }

    // 5. Upper jawline blade
    vec2 s5 = dh_sdFrillBlade(q, vec3(0.102, -0.028, -0.018), vec3(0.172, -0.048, -0.140), vec3(0.222, -0.068, -0.240), 0.024, 0.0020);
    if (s5.x < dBest) { dBest = s5.x; tBest = s5.y; }

    // 6. Mid jawline blade
    vec2 s6 = dh_sdFrillBlade(q, vec3(0.088, -0.058, 0.002), vec3(0.148, -0.088, -0.112), vec3(0.188, -0.116, -0.198), 0.022, 0.0020);
    if (s6.x < dBest) { dBest = s6.x; tBest = s6.y; }

    // 7. Lower jaw / gular blade
    vec2 s7 = dh_sdFrillBlade(q, vec3(0.074, -0.082, 0.028), vec3(0.120, -0.116, -0.072), vec3(0.150, -0.148, -0.150), 0.019, 0.0020);
    if (s7.x < dBest) { dBest = s7.x; tBest = s7.y; }

    // 8. Secondary upper brow-tail spur (connects brow ridge smoothly into temple fan)
    vec2 s8 = dh_sdFrillBlade(q, vec3(0.098, 0.102, 0.040), vec3(0.150, 0.132, -0.055), vec3(0.188, 0.152, -0.145), 0.018, 0.0020);
    if (s8.x < dBest) { dBest = s8.x; tBest = s8.y; }

    // 9. Secondary cheek-ridge overlap spur (creates lush layered feather ruff)
    vec2 s9 = dh_sdFrillBlade(q, vec3(0.110, 0.028, 0.032), vec3(0.165, 0.036, -0.068), vec3(0.205, 0.040, -0.155), 0.018, 0.0020);
    if (s9.x < dBest) { dBest = s9.x; tBest = s9.y; }

    // 10. Forehead / Crown central & paracentral feathered crest spikes (between horns!)
    vec2 c0 = dh_sdFrillBlade(q, vec3(0.000, 0.098, 0.125), vec3(0.000, 0.138, 0.045), vec3(0.000, 0.172, -0.040), 0.017, 0.0020);
    if (c0.x < dBest) { dBest = c0.x; tBest = c0.y; }

    vec2 c1 = dh_sdFrillBlade(q, vec3(0.000, 0.112, 0.065), vec3(0.000, 0.172, -0.032), vec3(0.000, 0.228, -0.135), 0.022, 0.0020);
    if (c1.x < dBest) { dBest = c1.x; tBest = c1.y; }

    vec2 c2 = dh_sdFrillBlade(q, vec3(0.034, 0.112, 0.032), vec3(0.050, 0.172, -0.072), vec3(0.066, 0.224, -0.175), 0.020, 0.0020);
    if (c2.x < dBest) { dBest = c2.x; tBest = c2.y; }

    vec2 c3 = dh_sdFrillBlade(q, vec3(0.000, 0.118, -0.030), vec3(0.000, 0.178, -0.135), vec3(0.000, 0.218, -0.245), 0.022, 0.0020);
    if (c3.x < dBest) { dBest = c3.x; tBest = c3.y; }

    // Keep frills pearl-ivory/champagne (MAT = 1.0) so tips grade smoothly without hard brown cutoffs!
    return vec2(dBest, 1.0);
}

// ============================================================================
// EXPORTED HERO SDF: vec2 dh_sdDragonHead(vec3 p)
// ============================================================================
vec2 dh_sdDragonHead(vec3 p) {
    // Conservative bounding sphere early exit (r = 1.05)
    float dBound = length(p - vec3(0.0, 0.08, -0.04)) - 1.05;
    if (dBound > 0.15) {
        return vec2(dBound, 1.0);
    }

    vec3 q = vec3(abs(p.x), p.y, p.z);

    // ------------------------------------------------------------------------
    // 1. Regal Aerodynamic Cranium & Sleek Tapered Wedge Snout
    // ------------------------------------------------------------------------
    // Refined cranium & occipital base
    float dCranium = dh_sdEllipsoid(q - vec3(0.0, 0.032, -0.030), vec3(0.118, 0.098, 0.185));
    float dOcciput = dh_sdEllipsoid(q - vec3(0.0, -0.022, -0.125), vec3(0.095, 0.088, 0.120));
    float dSkull = dh_smin(dCranium, dOcciput, 0.050);

    // Sleek tapered upper snout (narrower, wedge-like, noble profile)
    vec2 snoutCore = dh_sdTaperedCapsule(q, vec3(0.0, 0.030, 0.050), vec3(0.0, -0.018, 0.455), 0.088, 0.034);
    float dSnoutEll = dh_sdEllipsoid(q - vec3(0.0, 0.008, 0.255), vec3(0.072, 0.056, 0.245));
    float dSnout = dh_smin(snoutCore.x, dSnoutEll, 0.038);

    // Crisp, slightly convex dorsal nasal bridge (sweeps gracefully down to nose tip)
    vec2 nasalBridge = dh_sdQuadBezier(q, vec3(0.0, 0.092, 0.045), vec3(0.0, 0.054, 0.275), vec3(0.0, 0.002, 0.478));
    float dNasal = nasalBridge.x - mix(0.036, 0.018, nasalBridge.y);
    dSnout = dh_smin(dSnout, dNasal, 0.028);

    // Sculpted, slightly flared aerodynamic muzzle tip
    float dMuzzle = dh_sdEllipsoid(q - vec3(0.0, -0.016, 0.478), vec3(0.050, 0.035, 0.058));
    dSnout = dh_smin(dSnout, dMuzzle, 0.026);

    // Subtle concave loreal hollow in front of eyes (makes snout & brow pop!)
    float dLorealHollow = dh_sdEllipsoid(q - vec3(0.078, 0.034, 0.305), vec3(0.032, 0.028, 0.095));
    dSnout = dh_smax(dSnout, -dLorealHollow, 0.028);

    // Raised sculpted nostril hoods on snout tip
    vec2 nostrilHood = dh_sdTaperedCapsule(q, vec3(0.036, 0.016, 0.462), vec3(0.050, 0.023, 0.405), 0.014, 0.009);
    dSnout = dh_smin(dSnout, nostrilHood.x, 0.013);

    dSkull = dh_smin(dSkull, dSnout, 0.045);

    // ------------------------------------------------------------------------
    // 2. Fierce Overhanging Supraorbital Brow Ridges & Cheekbones
    // ------------------------------------------------------------------------
    // Sharp overhanging supraorbital brow sweeping from nasal bridge over eye to horn root
    vec2 browCurve = dh_sdQuadBezier(q, vec3(0.034, 0.064, 0.268), vec3(0.114, 0.098, 0.155), vec3(0.092, 0.132, -0.018));
    float rBrow = mix(0.015, 0.026, browCurve.y) * (1.0 + 0.18 * sin(browCurve.y * 3.14159));
    float dBrow = browCurve.x - rBrow;
    dSkull = dh_smin(dSkull, dBrow, 0.020);

    // Angular zygomatic cheekbone sweeping under eye into cheek frills
    vec2 cheekCurve = dh_sdQuadBezier(q, vec3(0.072, 0.010, 0.228), vec3(0.122, 0.018, 0.095), vec3(0.124, 0.026, -0.040));
    float dCheek = cheekCurve.x - mix(0.015, 0.024, cheekCurve.y);
    dSkull = dh_smin(dSkull, dCheek, 0.022);

    // Sculpted upper lip / maxillary rim overhanging the mouth crease
    vec2 maxLip = dh_sdQuadBezier(q, vec3(0.036, -0.026, 0.472), vec3(0.074, -0.032, 0.265), vec3(0.106, -0.012, 0.055));
    float dMaxLip = maxLip.x - mix(0.015, 0.022, maxLip.y);
    dSkull = dh_smin(dSkull, dMaxLip, 0.018);

    // ------------------------------------------------------------------------
    // 3. Sleek Lower Mandible & Carved Noble Chin
    // ------------------------------------------------------------------------
    vec2 jawSide = dh_sdQuadBezier(q, vec3(0.000, -0.058, 0.445), vec3(0.058, -0.064, 0.240), vec3(0.092, -0.056, -0.020));
    float dJaw = jawSide.x - mix(0.022, 0.035, jawSide.y);
    float dChin = dh_sdEllipsoid(q - vec3(0.0, -0.060, 0.425), vec3(0.036, 0.022, 0.058));
    dJaw = dh_smin(dJaw, dChin, 0.020);
    float dThroat = dh_sdEllipsoid(q - vec3(0.0, -0.066, 0.135), vec3(0.068, 0.038, 0.245));
    dJaw = dh_smin(dJaw, dThroat, 0.030);

    dSkull = dh_smin(dSkull, dJaw, 0.024);

    // ------------------------------------------------------------------------
    // 4. Crisp Sculpted Carvings: Regal Smirk Mouth, Deep Nostrils & Eye Socket
    // ------------------------------------------------------------------------
    // Razor-sharp closed regal dragon smirk mouth crease along sides of snout
    vec2 mouthCurve = dh_sdQuadBezier(q, vec3(0.024, -0.042, 0.488), vec3(0.075, -0.052, 0.265), vec3(0.106, -0.024, 0.042));
    float dMouthCut = mouthCurve.x - 0.0115;
    dSkull = dh_smax(dSkull, -dMouthCut, 0.005);

    // Crisp front lip seam
    vec2 frontMouth = dh_sdTaperedCapsule(q, vec3(0.0, -0.041, 0.512), vec3(0.026, -0.042, 0.488), 0.0075, 0.009);
    dSkull = dh_smax(dSkull, -frontMouth.x, 0.0045);

    // Deeply carved reptilian teardrop slit nostrils clearly readable on snout tip
    vec2 nostrilSlit = dh_sdTaperedCapsule(q, vec3(0.044, 0.006, 0.460), vec3(0.053, 0.016, 0.418), 0.0115, 0.0055);
    dSkull = dh_smax(dSkull, -nostrilSlit.x, 0.0035);

    // Deeply recessed orbital socket tucked cleanly under overhanging brow
    vec3 eyeCenter = vec3(0.086, 0.050, 0.165);
    vec3 pe = q - eyeCenter;
    float dSocket = dh_sdEllipsoid(pe - vec3(0.018, -0.001, 0.003), vec3(0.036, 0.022, 0.042));
    dSkull = dh_smax(dSkull, -dSocket, 0.007);

    // Fierce, sculpted upper & lower scaly eyelids hugging eyeball in a sleek almond slant
    vec2 upperLid = dh_sdQuadBezier(q, vec3(0.076, 0.045, 0.214), vec3(0.110, 0.071, 0.165), vec3(0.104, 0.068, 0.116));
    float dUpperLid = upperLid.x - 0.0145;
    vec2 lowerLid = dh_sdQuadBezier(q, vec3(0.076, 0.040, 0.212), vec3(0.106, 0.027, 0.165), vec3(0.105, 0.048, 0.116));
    float dLowerLid = lowerLid.x - 0.0125;
    dSkull = dh_smin(dSkull, dUpperLid, 0.007);
    dSkull = dh_smin(dSkull, dLowerLid, 0.007);

    // ------------------------------------------------------------------------
    // 5. Refined Micro-Scale Relief & Ventral Chin Plate Segmentation
    // ------------------------------------------------------------------------
    // Strictly confine ventral plates to true underside of chin/throat (never creeping onto jaw side!)
    float ventralMask = (1.0 - smoothstep(-0.076, -0.062, q.y)) * (1.0 - smoothstep(0.032, 0.058, q.x)) * smoothstep(-0.14, 0.02, q.z);
    float chevronZ = q.z * 24.0 - q.x * 10.0;
    float vGroove = smoothstep(0.0, 0.16, abs(fract(chevronZ) - 0.5));
    float vPlateRelief = (vGroove - 0.5) * 0.0030 * ventralMask;

    // Fade fine scales smoothly around eye, eyelids, nostrils, and nose pad
    float eyeSafe = smoothstep(0.042, 0.070, length(pe));
    float nostrilSafe = smoothstep(0.026, 0.060, length(q - vec3(0.046, 0.009, 0.445)));
    float muzzleSafe = 1.0 - smoothstep(0.42, 0.49, q.z) * 0.65;
    float scaleMask = (1.0 - ventralMask) * eyeSafe * nostrilSafe * muzzleSafe;
    float scaleH = dh_scaleRelief(p) * 0.0014 * scaleMask;

    dSkull = (dSkull - scaleH - vPlateRelief) * 0.72;

    float skullMat = (ventralMask > 0.55) ? 2.0 : 1.0;
    vec2 res = vec2(dSkull, skullMat);

    // ------------------------------------------------------------------------
    // 6. Swept-Back Crown, Temple, Cheek & Jawline Feathered-Crest Frills
    // ------------------------------------------------------------------------
    vec2 frills = dh_sdFrills(q);
    float dJoined = dh_smin(res.x, frills.x, 0.020);
    if (frills.x < res.x + 0.005) {
        res = vec2(dJoined, frills.y);
    } else {
        res.x = dJoined;
    }

    // ------------------------------------------------------------------------
    // 7. Twin Sweeping S-Curved Ringed Horns (MAT = 3.0)
    // ------------------------------------------------------------------------
    float hornT = 0.0;
    float dHorns = dh_sdHorns(q, hornT);
    float dHornBlend = dh_smin(res.x, dHorns, 0.015);
    if (dHorns < res.x + 0.003) {
        res = vec2(dHornBlend, 3.0);
    } else {
        res.x = dHornBlend;
    }

    // ------------------------------------------------------------------------
    // 8. Glossy Deep-Set Spherical Eyeballs (MAT = 5.0)
    // ------------------------------------------------------------------------
    float dEye = length(pe) - 0.032;
    res = dh_opU(res, vec2(dEye, 5.0));

    return res;
}

// ============================================================================
// STANDALONE HERO SHOWCASE (640x640 Close-Up 3/4 Turnaround Portrait)
// ============================================================================


vec3 dh_shadeEye(vec3 p, vec3 n, vec3 v, vec3 keyDir, vec3 keyCol) {
    vec3 q = vec3(abs(p.x), p.y, p.z);
    vec3 eyeCenter = vec3(0.086, 0.050, 0.165);
    vec3 ep = normalize(q - eyeCenter);

    // Predatory forward-angled gaze (~28 deg outward) so both eyes track fiercely from Front, 3/4 & Side!
    vec3 gaze = normalize(vec3(0.48, -0.03, 0.88));
    vec3 upAxis = normalize(vec3(0.0, 1.0, 0.0) - gaze * gaze.y);
    vec3 sideAxis = cross(upAxis, gaze);

    float u = dot(ep, sideAxis);
    float vv = dot(ep, upAxis);
    float forward = dot(ep, gaze);
    float fwdMask = smoothstep(-0.10, 0.25, forward);
    float r = length(vec2(u, vv));

    // Radial iris striations
    float ang = atan(vv, u);
    float fibers = 0.5 + 0.5 * sin(ang * 28.0 + fbm(vec2(ang * 3.0, r * 14.0), 3) * 2.5);

    // Vivid luminous golden-amber dragon iris filling the almond opening
    vec3 innerGold = vec3(1.00, 0.82, 0.14);
    vec3 midAmber  = vec3(0.98, 0.48, 0.03);
    vec3 outerRim  = vec3(0.38, 0.14, 0.02);

    vec3 irisCol = mix(innerGold, midAmber, smoothstep(0.18, 0.58, r));
    irisCol *= (0.86 + 0.28 * fibers);
    irisCol = mix(irisCol, outerRim, smoothstep(0.60, 0.80, r));
    irisCol = mix(irisCol, vec3(0.12, 0.06, 0.02), smoothstep(0.78, 0.94, r));

    // Razor-sharp vertical reptilian slit pupil (smoothly masked, zero hard popping while orbiting!)
    float slitH = 0.52;
    float slitY = clamp(vv / slitH, -1.0, 1.0);
    float slitHalfW = 0.092 * sqrt(max(0.0, 1.0 - slitY * slitY));
    float pupilMask = (1.0 - smoothstep(slitHalfW - 0.012, slitHalfW + 0.014, abs(u))) *
                      (1.0 - smoothstep(slitH - 0.02, slitH + 0.02, abs(vv))) *
                      fwdMask;
    irisCol = mix(irisCol, vec3(0.004, 0.002, 0.001), pupilMask);

    // Self-luminous golden gaze
    float irisGlow = (1.0 - pupilMask) * (1.0 - smoothstep(0.20, 0.82, r)) * fwdMask;
    vec3 col = irisCol * (0.62 + 1.55 * irisGlow);

    // Glossy wet cornea specular catchlights
    vec3 hKey = normalize(keyDir + v);
    float spec1 = pow(max(dot(n, hKey), 0.0), 220.0) * 3.2;
    vec3 rimDir = normalize(vec3(-0.55, 0.55, 0.65));
    float spec2 = pow(max(dot(n, normalize(rimDir + v)), 0.0), 100.0) * 0.85;
    float fres = pow(1.0 - max(dot(n, v), 0.0), 4.0);

    col += keyCol * spec1 + vec3(0.82, 0.90, 1.0) * (spec2 + fres * 0.24);
    return col;
}


vec3 gSpA0, gSpB0, gSpC0, gSpC1, gSpC2;
vec3 gTailP[21];
vec3 gTailBMin, gTailBMax;
// ============================================================================

const float DB_MAT_SCALES  = 1.0;
const float DB_MAT_CHEVRON = 2.0;
const float DB_MAT_SPINE   = 3.0;

// --- Smooth min / max helpers ---
float db_smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / max(k, 1e-5), 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

float db_smax(float a, float b, float k) {
    return -db_smin(-a, -b, k);
}

vec2 db_opU(vec2 a, vec2 b) {
    return (a.x < b.x) ? a : b;
}

// --- Analytic closest point on 3D Quadratic Bezier ---
// Returns vec2(distSq, t) where t in [0, 1]
vec2 db_bezierClosest(vec3 pos, vec3 A, vec3 B, vec3 C) {
    vec3 a = B - A;
    vec3 b = A - 2.0 * B + C;
    vec3 c = a * 2.0;
    vec3 d = A - pos;

    float bb = dot(b, b);
    if (bb < 1e-8) {
        vec3 pa = pos - A;
        vec3 ca = C - A;
        float t = clamp(dot(pa, ca) / max(dot(ca, ca), 1e-8), 0.0, 1.0);
        vec3 diff = pa - ca * t;
        return vec2(dot(diff, diff), t);
    }

    float kk = 1.0 / bb;
    float kx = kk * dot(a, b);
    float ky = kk * (2.0 * dot(a, a) + dot(d, b)) / 3.0;
    float kz = kk * dot(d, a);

    float p  = ky - kx * kx;
    float p3 = p * p * p;
    float q  = kx * (2.0 * kx * kx - 3.0 * ky) + kz;
    float h  = q * q + 4.0 * p3;

    float resDistSq = 1e20;
    float resT = 0.0;

    if (h >= 0.0) {
        h = sqrt(h);
        vec2 x = (vec2(h, -h) - q) * 0.5;
        vec2 uv = sign(x) * pow(abs(x), vec2(1.0 / 3.0));
        float t = clamp(uv.x + uv.y - kx, 0.0, 1.0);
        vec3 qv = d + (c + b * t) * t;
        resDistSq = dot(qv, qv);
        resT = t;
    } else {
        float z = sqrt(max(0.0, -p));
        float v = acos(clamp(q / (p * z * 2.0), -1.0, 1.0)) / 3.0;
        float m = cos(v);
        float n = sin(v) * 1.732050808;
        vec3 tv = clamp(vec3(m + m, -n - m, n - m) * z - kx, 0.0, 1.0);

        vec3 q0 = d + (c + b * tv.x) * tv.x;
        float d0 = dot(q0, q0);
        resDistSq = d0;
        resT = tv.x;

        vec3 q1 = d + (c + b * tv.y) * tv.y;
        float d1 = dot(q1, q1);
        if (d1 < resDistSq) { resDistSq = d1; resT = tv.y; }

        vec3 q2 = d + (c + b * tv.z) * tv.z;
        float d2 = dot(q2, q2);
        if (d2 < resDistSq) { resDistSq = d2; resT = tv.z; }
    }
    return vec2(resDistSq, resT);
}

// --- Spine Query Result ---
struct db_SpineSample {
    vec3  pos;      // Closest point on spine
    vec3  T;        // Unit tangent (head -> tail)
    vec3  U;        // Unit dorsal normal (points toward dorsal spine crest)
    vec3  R;        // Unit lateral normal (+X side)
    float s;        // Continuous arc-length along spine [0.0 .. ~5.42]
    float lx;       // Signed lateral offset along R
    float ly;       // Signed dorsal-ventral offset along U (+ dorsal, - ventral)
    float lz;       // Signed offset along T (0 interior, nonzero at caps)
    float dist;     // Euclidean distance to spine centerline
};

// C1-continuous 5-segment Quadratic Bezier spine from skull base to whip tail tip.
// Carefully tuned so dorsal radius of curvature never folds at neck-to-back junction!
db_SpineSample db_sampleSpine(vec3 p) {
    // Live animated Bezier Neck, Chest & Pelvis (Segs 0..2)
    vec3 A0 = gSpA0;
    vec3 B0 = gSpB0;
    vec3 C0 = gSpC0;

    vec3 A1 = C0;
    vec3 B1 = C0 + 1.15 * (C0 - B0);
    vec3 C1 = gSpC1;

    vec3 A2 = C1;
    vec3 B2 = C1 + 0.56 * (C1 - B1);
    vec3 C2 = gSpC2;

    vec2 r0 = db_bezierClosest(p, A0, B0, C0);
    vec2 r1 = db_bezierClosest(p, A1, B1, C1);
    vec2 r2 = db_bezierClosest(p, A2, B2, C2);

    float bestD2 = r0.x;
    float bestT  = r0.y;
    vec3  bA = A0, bB = B0, bC = C0;
    float sStart = 0.00, sLen = 0.88;

    if (r1.x < bestD2) { bestD2 = r1.x; bestT = r1.y; bA = A1; bB = B1; bC = C1; sStart = 0.88; sLen = 0.84; }
    if (r2.x < bestD2) { bestD2 = r2.x; bestT = r2.y; bA = A2; bB = B2; bC = C2; sStart = 1.72; sLen = 0.86; }

    float om = 1.0 - bestT;
    vec3 Q  = om * om * bA + 2.0 * om * bestT * bB + bestT * bestT * bC;
    vec3 dQ = 2.0 * om * (bB - bA) + 2.0 * bestT * (bC - bB);
    vec3 T  = normalize(dQ + vec3(0.0, 0.0, -1e-6));
    float sVal = sStart + bestT * sLen;

    // TRUE 20-BONE ARTICULATED WHIP TAIL (gTailP[0..20], exact C1 smooth curvature, zero kinks!)
    vec3 tbDist = max(gTailBMin - p, p - gTailBMax);
    float tbOut = length(max(tbDist, 0.0));
    if (tbOut * tbOut < bestD2) {
        int bestSeg = -1;
        float bestH = 0.0;
        for (int ti = 0; ti < 20; ti++) {
            vec3 ta = gTailP[ti];
            vec3 tb = gTailP[ti + 1];
            vec3 ba = tb - ta;
            vec3 pa = p - ta;
            float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
            vec3 diff = pa - ba * h;
            float d2 = dot(diff, diff);
            if (d2 < bestD2) {
                bestD2  = d2;
                bestSeg = ti;
                bestH   = h;
            }
        }
        if (bestSeg >= 0) {
            vec3 ta = gTailP[bestSeg];
            vec3 tb = gTailP[bestSeg + 1];
            Q = mix(ta, tb, bestH);
            // Smoothly interpolated vertebra tangent across joints -> zero faceted creases!
            vec3 tPrev = (bestSeg > 0)  ? normalize(ta - gTailP[bestSeg - 1]) : normalize(C2 - B2);
            vec3 tCur  = normalize(tb - ta);
            vec3 tNext = (bestSeg < 19) ? normalize(gTailP[bestSeg + 2] - tb) : tCur;
            vec3 tA = normalize(tPrev + tCur);
            vec3 tB = normalize(tCur + tNext);
            T = normalize(mix(tA, tB, bestH));
            sVal = 2.58 + (float(bestSeg) + bestH) * 0.142;
        }
    }

    // Twist-free anatomical frame: U always points dorsally (back/outer tail), R points +X
    vec3 U = normalize(cross(vec3(1.0, 0.0, 0.0), T));
    vec3 R = normalize(cross(T, U));

    vec3 rel = p - Q;

    db_SpineSample sp;
    sp.pos  = Q;
    sp.T    = T;
    sp.U    = U;
    sp.R    = R;
    sp.s    = sVal;
    sp.lx   = dot(rel, R);
    sp.ly   = dot(rel, U);
    sp.lz   = dot(rel, T);
    sp.dist = sqrt(max(0.0, bestD2));
    return sp;
}

// --- Anatomical Cross-Section Radii along Spine Arc-Length s ---
// Returns vec3(rx, ry_dorsal, ry_ventral)
vec3 db_spineRadii(float s) {
    // 1. Sleek swan-neck profile (s = 0.0 .. 0.90): skull base r=0.140 -> mid-neck r=0.168 -> base r=0.205
    float neckT = clamp(s / 0.90, 0.0, 1.0);
    float rNeckX = mix(0.132, 0.205, smoothstep(0.0, 1.0, neckT));
    float rNeckD = mix(0.140, 0.175, smoothstep(0.0, 1.0, neckT));
    float rNeckV = mix(0.140, 0.245, smoothstep(0.0, 1.0, neckT));

    // 2. Proud aerodynamic keel chest swell (centered around s = 1.18) — muscular, NOT bulbous!
    float chestEnv = exp(-pow((s - 1.18) / 0.36, 2.0));
    // 3. Tucked athletic waist hollow (centered around s = 1.94)
    float waistEnv = exp(-pow((s - 1.94) / 0.30, 2.0));
    // 4. Muscular pelvis / haunches (centered around s = 2.44)
    float pelvisEnv = exp(-pow((s - 2.44) / 0.32, 2.0));

    // Torso baseline (s = 0.90 .. 2.60)
    float rxTorso = 0.212 + 0.088 * chestEnv - 0.042 * waistEnv + 0.065 * pelvisEnv;
    float rdTorso = 0.182 + 0.025 * chestEnv - 0.012 * waistEnv + 0.038 * pelvisEnv;
    float rvTorso = 0.200 + 0.125 * chestEnv - 0.052 * waistEnv + 0.042 * pelvisEnv;

    // 5. Sweeping whip tail (s = 2.58 .. 5.42)
    float tailT = clamp((s - 2.50) / (5.42 - 2.50), 0.0, 1.0);
    // Smooth power taper from r=0.22 at pelvis down to razor whip tip r=0.008
    float rTail = mix(0.220, 0.008, pow(tailT, 0.78));
    rTail *= mix(1.0, 0.45, smoothstep(0.88, 1.0, tailT));

    // Blend Neck -> Torso -> Tail smoothly
    float bNT = smoothstep(0.72, 1.04, s);
    float bTT = smoothstep(2.42, 2.78, s);

    float rx = mix(mix(rNeckX, rxTorso, bNT), rTail * 0.96, bTT);
    float rd = mix(mix(rNeckD, rdTorso, bNT), rTail * 1.05, bTT);
    float rv = mix(mix(rNeckV, rvTorso, bNT), rTail * 0.90, bTT);

    // Subtle taper right at skull attachment cap so it nests cleanly into head
    float skullCap = smoothstep(0.0, 0.06, s);
    rx *= mix(0.92, 1.0, skullCap);
    rd *= mix(0.92, 1.0, skullCap);
    rv *= mix(0.92, 1.0, skullCap);

    return vec3(rx, rd, rv);
}

// --- 3D Overlapping Staggered Diamond/Teardrop Dragon Scales ---
// Returns scale relief height in [0, 1] (0 = deep recessed seam, 1 = raised scale peak/keel)
float db_evalBodyScales(float s, float absTheta, float rLocal) {
    // Sculptural scale sizing matching 01-three-quarter.png (crisp individual diamond/teardrop tiles)
    float circFreq = mix(7.6, 3.6, smoothstep(2.2, 5.1, s));
    float longFreq = mix(9.2, 14.5, smoothstep(2.6, 5.1, s));

    // Slightly larger armor scales on upper flanks/back/upper tail
    float u = s * longFreq;
    float v = absTheta * circFreq;

    float h = 0.0;

    // Layer A
    {
        vec2 cell = vec2(fract(u) - 0.5, fract(v) - 0.5);
        // Teardrop/diamond pointing toward +u (tailward)
        float d = abs(cell.y) * 1.18 + max(0.0, cell.x) * 1.12 + max(0.0, -cell.x) * 0.62;
        float dome = 1.0 - smoothstep(0.14, 0.56, d);
        float ramp = smoothstep(-0.46, 0.36, cell.x);
        // Crisp central keel ridge along each scale
        float keel = exp(-abs(cell.y) * 8.5) * (1.0 - smoothstep(0.0, 0.48, abs(cell.x))) * 0.32;
        float sc = dome * (0.40 + 0.60 * ramp) + dome * keel;
        h = max(h, sc);
    }

    // Layer B (half-step staggered in both u and v)
    {
        vec2 cell = vec2(fract(u + 0.5) - 0.5, fract(v + 0.5) - 0.5);
        float d = abs(cell.y) * 1.18 + max(0.0, cell.x) * 1.12 + max(0.0, -cell.x) * 0.62;
        float dome = 1.0 - smoothstep(0.14, 0.56, d);
        float ramp = smoothstep(-0.46, 0.36, cell.x);
        float keel = exp(-abs(cell.y) * 8.5) * (1.0 - smoothstep(0.0, 0.48, abs(cell.x))) * 0.32;
        float sc = dome * (0.40 + 0.60 * ramp) + dome * keel;
        h = max(h, sc);
    }

    // Fade scales gently near razor whip tip where radius is tiny
    h *= smoothstep(0.014, 0.045, rLocal);
    return clamp(h, 0.0, 1.0);
}

// --- Overlapping Ventral Chevron Belly & Throat Plates ---
// Returns vec2(plateHeight [0..1], plateMask [0..1])
vec2 db_evalVentralChevrons(float s, float absTheta, float rLocal) {
    // Ventral angle measured from straight down (ly < 0 -> absTheta near PI)
    float thetaV = 3.14159265 - absTheta; // 0 at ventral centerline, PI at dorsal crest

    // Half-angle of the chevron armor strip along the body:
    // Clean strip on throat, flaring proudly across the keel chest, narrowing along belly & tail
    float chestFlare = exp(-pow((s - 1.16) / 0.38, 2.0));
    float stripHalfAng = 0.58 + 0.30 * chestFlare - 0.08 * smoothstep(1.6, 2.2, s)
                         + 0.04 * smoothstep(2.5, 4.0, s);

    // Crisp transition edge between ventral plates and lateral diamond scales
    float mask = 1.0 - smoothstep(stripHalfAng - 0.08, stripHalfAng + 0.02, thetaV);

    // Compensate for convex outer chest arc-length so chest plates are sleek & evenly spaced (~12-14 plates!)
    // Use integrated monotonic phase so frequency modulation never causes backward phase!
    float sPhase = s * 13.8 + 1.65 * tanh((s - 1.16) * 2.4) + 1.65;
    // Pronounced V-chevron angle pointing tailward (+s), matching 02-front-and-rear.png!
    float chevCoord = sPhase - 1.45 * thetaV;
    float f = fract(chevCoord);

    // Sleek overlapping shingle plates: smooth bevelled rise + crisp trailing overlap step
    float stepUp = smoothstep(0.0, 0.16, f);
    float stepDn = 1.0 - smoothstep(0.84, 0.98, f);
    float ramp = 0.32 + 0.68 * smoothstep(0.06, 0.85, f);
    float plateH = stepUp * stepDn * ramp;

    // Subtle central ventral keel facet (02-front-and-rear.png) + crisp flanking border welt
    float keelRidge = 0.14 * exp(-pow(thetaV * 6.5, 2.0));
    float edgeLip = 0.22 * exp(-pow((thetaV - stripHalfAng + 0.05) * 16.0, 2.0));

    float h = clamp(plateH + keelRidge + edgeLip, 0.0, 1.0);
    h *= smoothstep(0.012, 0.038, rLocal);
    return vec2(h, mask);
}

// --- Swept-Back Overlapping Dorsal Spine Crest + Twin Paraspinal Armor Ridges ---
// Returns vec2(dist, matId)
vec2 db_sdDorsalCrest(db_SpineSample sp, vec3 rad) {
    float s = sp.s;
    // Crest runs from just behind skull base (s=0.05) all the way to near whip tip (s=5.32)
    if (s < 0.02 || s > 5.36) return vec2(1e5, DB_MAT_SCALES);

    // Fast bounding prune around the dorsal ridge
    float dQuick = length(vec2(sp.lx, max(0.0, sp.ly - rad.y - 0.16)));
    if (sp.ly < rad.y * 0.20 || dQuick > 0.28) return vec2(1e5, DB_MAT_SCALES);

    // Height envelope matching 03-side-profiles.png & 01-three-quarter.png:
    //   - Tall fierce swept-back daggers down the entire back of the neck (s = 0.06 .. 0.88)
    //   - Lower tight crest right between the wing roots (s = 0.98 .. 1.42)
    //   - Rising boldly along lower back, pelvis, and sweeping ALL the way down the outer tail!
    float neckCrest = exp(-pow((s - 0.44) / 0.36, 2.0)) * 0.138;
    float wingDip   = 1.0 - 0.54 * exp(-pow((s - 1.15) / 0.24, 2.0));
    float endFade   = smoothstep(0.04, 0.14, s) * (1.0 - smoothstep(4.95, 5.36, s));

    // Bold dorsal crest along lower back & sweeping whip tail (tall enough to silhouette down entire C-curve!)
    float tailT = clamp((s - 1.50) / (5.34 - 1.50), 0.0, 1.0);
    float tailH = mix(0.118, 0.022, pow(tailT, 0.72));

    float spineH = max(neckCrest, tailH * wingDip) * endFade;
    // Extra dramatic dorsal ridge on lower back / upper-mid tail (s = 1.85 .. 3.85)
    spineH += 0.030 * exp(-pow((s - 2.85) / 0.95, 2.0)) * endFade;

    // Monotonic spine cell phase (finer spacing near whip tip, never causes phase folding)
    float uCell = s * 10.8 + 0.9 * max(0.0, s - 2.8) * 1.4;
    float id0 = floor(uCell);
    float localPitch = 1.0 / (10.8 + 1.26 * step(2.8, s));

    float bestD = 1e5;
    float bestTipFrac = 0.0;

    // Evaluate 3 overlapping cells (i = -2..0) so long swept-back curved daggers NEVER clip!
    for (int i = -2; i <= 0; i++) {
        float cid = id0 + float(i);
        // Convert cell offset to world arc-length delta
        float ds = (uCell - (cid + 0.5)) * localPitch;

        // Root anchored inside dorsal surface for seamless sculptural weld
        float dh = sp.ly - (rad.y - 0.018);
        float hNorm = clamp(dh / max(spineH, 0.008), 0.0, 1.35);

        // Swept-back curved dagger/leaf silhouette (+ds is tailward)
        float sweep = 1.18 * dh + 2.40 * dh * dh;
        float dsSwept = ds - sweep;

        // Blade thickness in X tapers to a razor dorsal keel
        float baseThick = mix(0.022, 0.006, smoothstep(2.2, 5.2, s));
        float halfThick = baseThick * (1.0 - 0.85 * clamp(hNorm, 0.0, 1.0));

        // Blade chord length in s tapers to a sharp curved dagger tip
        float baseChord = localPitch * 0.86;
        float halfChord = baseChord * pow(max(0.0, 1.0 - clamp(hNorm, 0.0, 1.0)), 0.72);

        float dChord = abs(dsSwept) - halfChord;
        float dThick = abs(sp.lx) - halfThick;
        float dHeight = max(-dh, dh - spineH);

        // Sleek diamond-leaf blade cross-section
        float dBlade = max(dHeight, max(dChord * 0.70 + abs(sp.lx) * 0.36, dThick));
        dBlade -= 0.0022 * (1.0 - clamp(hNorm, 0.0, 1.0));

        if (dBlade < bestD) {
            bestD = dBlade;
            bestTipFrac = hNorm;
        }
    }

    // Twin flanking paraspinal overlapping armor ridge scales (04-top-and-underside.png)
    // Smoothly faded through concave neck-base crook (s ~ 0.95) for a clean silhouette
    float crookFade = 1.0 - 0.90 * exp(-pow((s - 0.95) / 0.22, 2.0));
    float sideEnv = smoothstep(0.15, 0.42, s) * (1.0 - smoothstep(4.35, 5.05, s)) * crookFade;
    if (sideEnv > 0.01) {
        float uSide = uCell * 0.85 + 0.5;
        float sid0 = floor(uSide);
        float sidePitch = localPitch / 0.85;
        float sideOffX = rad.x * 0.42;
        float sideH = spineH * 0.44 * sideEnv;

        for (int j = -1; j <= 0; j++) {
            float cid = sid0 + float(j);
            float ds = (uSide - (cid + 0.5)) * sidePitch;
            float sx = abs(sp.lx) - sideOffX;
            float sy = sp.ly - (rad.y * 0.80);

            // Tilt flanking armor scutes outward and backward along spine
            float dh = sy * 0.85 + sx * 0.52;
            float lat = sx * 0.85 - sy * 0.52;
            float hN = clamp(dh / max(sideH, 0.006), 0.0, 1.25);
            float dsSw = ds - 1.15 * dh;

            float dScute = max(
                max(-dh, dh - sideH),
                max(abs(dsSw) - sidePitch * 0.62 * (1.0 - 0.84 * clamp(hN, 0.0, 1.0)),
                    abs(lat) - 0.022 * (1.0 - 0.68 * clamp(hN, 0.0, 1.0)))
            );
            dScute -= 0.003;
            if (dScute < bestD) {
                bestD = dScute;
                bestTipFrac = hN * 0.52;
            }
        }
    }

    // Assign golden spine tip material on upper half of dorsal daggers
    float mat = (bestTipFrac > 0.40) ? DB_MAT_SPINE : DB_MAT_SCALES;
    // Conservative Lipschitz factor for swept curved blade transform
    return vec2(bestD * 0.62, mat);
}

// --- Core Muscular Torso + Neck + Tail Base SDF (before micro-scales) ---
float db_sdBodyBase(db_SpineSample sp, vec3 rad) {
    float s = sp.s;
    float absX = abs(sp.lx);

    // Silky-smooth C-infinity dorsal vs ventral vertical radius (zero discontinuity at ly=0!)
    float ry = mix(rad.z, rad.y, smoothstep(-0.18, 0.18, sp.ly));
    float rx = rad.x;

    // 1. Proud aerodynamic ventral keel narrowing on the chest & neck (02-front-and-rear.png)
    // Wide, silky-smooth taper from ventral keel up to lateral ribcage (zero ledge!)
    float chestEnv = exp(-pow((s - 1.18) / 0.44, 2.0));
    float ventralMask = 1.0 - smoothstep(-0.95, 0.35, sp.ly / max(ry, 0.02));
    rx *= (1.0 - 0.14 * chestEnv * ventralMask);

    // 2. Sculpted pectoral muscle swells (left/right lower chest)
    float pecY = sp.ly + ry * 0.40;
    float pecX = absX - rx * 0.58;
    float pecSwell = exp(-(pecX * pecX) / 0.016 - (pecY * pecY) / 0.022)
                   * exp(-pow((s - 1.16) / 0.26, 2.0)) * 0.034;

    // 3. Shoulder-blade / scapular ridges (upper lateral chest/back, smooth behind neck crook)
    float scapY = sp.ly - ry * 0.34;
    float scapX = absX - rx * 0.72;
    float scapRidge = exp(-(scapX * scapX) / 0.014 - (scapY * scapY) / 0.016)
                    * exp(-pow((s - 1.34) / 0.24, 2.0)) * 0.018;

    // 4. Lateral neck sternocleidomastoid muscle cords
    float neckCord = exp(-pow((absX - rx * 0.68) / 0.055, 2.0) - pow((sp.ly + ry * 0.12) / 0.065, 2.0))
                   * smoothstep(0.05, 0.25, s) * (1.0 - smoothstep(0.75, 1.05, s)) * 0.014;

    // 5. Ribcage lateral fullness & athletic flank hollow into waist
    float ribFull = exp(-pow((s - 1.50) / 0.24, 2.0)) * exp(-pow((sp.ly + 0.04) / 0.14, 2.0)) * 0.018;

    // 6. Muscular pelvic haunch swells
    float hipY = sp.ly + ry * 0.04;
    float hipX = absX - rx * 0.68;
    float hipSwell = exp(-(hipX * hipX) / 0.018 - (hipY * hipY) / 0.018)
                   * exp(-pow((s - 2.40) / 0.26, 2.0)) * 0.032;

    // Subtle dorsal ridge peaking along the back and tail
    float dorsalPeak = exp(-pow(absX / max(rx * 0.42, 0.01), 2.0))
                     * smoothstep(0.0, 0.6, sp.ly / max(ry, 0.01)) * 0.014 * smoothstep(0.2, 1.0, s);

    // Ellipsoidal cross-section distance with endcap lz
    vec3 q = vec3(sp.lx / max(rx, 0.005), sp.ly / max(ry, 0.005), sp.lz / max(min(rx, ry), 0.005));
    float k0 = length(q);
    float rMin = min(rx, ry);
    float dEll = (k0 - 1.0) * rMin;

    // Subtract anatomical muscle swells
    dEll -= (pecSwell + scapRidge + neckCord + ribFull + hipSwell + dorsalPeak);

    return dEll;
}

// --- Exported Scale/Chevron Relief Mask for Material Crevice Shading ---
float db_bodyScaleMask(vec3 p) {
    db_SpineSample sp = db_sampleSpine(p);
    vec3 rad = db_spineRadii(sp.s);
    float rLocal = min(rad.x, min(rad.y, rad.z));
    float absTheta = acos(clamp(sp.ly / max(length(vec2(sp.lx, sp.ly)), 1e-5), -1.0, 1.0));

    vec2 chev = db_evalVentralChevrons(sp.s, absTheta, rLocal);
    float sc  = db_evalBodyScales(sp.s, absTheta, rLocal);
    return mix(sc, chev.x, chev.y);
}

// --- Exported Master Part 2 SDF: S-Curved Neck, Torso, Chevrons, Spine Crest & Whip Tail ---
vec2 db_sdDragonBody(vec3 p) {
    // Conservative bounding-box early exit for fast master-scene fusion
    vec3 bCenter = vec3(0.00,  0.00, -1.25);
    vec3 bHalf   = vec3(1.85,  2.15,  2.95);
    vec3 bq = abs(p - bCenter) - bHalf;
    float dBound = length(max(bq, 0.0)) + min(max(bq.x, max(bq.y, bq.z)), 0.0);
    if (dBound > 0.25) {
        return vec2(dBound + 0.10, DB_MAT_SCALES);
    }

    db_SpineSample sp = db_sampleSpine(p);
    vec3 rad = db_spineRadii(sp.s);
    float dBody = db_sdBodyBase(sp, rad);

    float matId = DB_MAT_SCALES;

    // Near-surface 1000x sculptural displacement (fast far-field, razor-sharp near-field)
    if (dBody < 0.085) {
        float rLocal = min(rad.x, min(rad.y, rad.z));
        float absTheta = acos(clamp(sp.ly / max(length(vec2(sp.lx, sp.ly)), 1e-5), -1.0, 1.0));

        // 1. Ventral chevron armor plates
        vec2 chev = db_evalVentralChevrons(sp.s, absTheta, rLocal);
        // 2. Overlapping 3D diamond/teardrop body scales
        float sc = db_evalBodyScales(sp.s, absTheta, rLocal);

        // Scale relief depth: crisp sculptural ZBrush relief
        float scaleAmp = mix(0.0072, 0.0024, smoothstep(2.8, 5.2, sp.s));
        scaleAmp *= (1.0 + 0.30 * smoothstep(0.8, 2.2, sp.s) * (1.0 - smoothstep(2.8, 4.0, sp.s)));

        // Ventral chevron plates: refined sleek interlocking shingles (not overly thick!)
        float chevAmp = mix(0.0072, 0.0025, smoothstep(2.8, 5.2, sp.s));
        float disp = mix(sc * scaleAmp, (chev.x - 0.15) * chevAmp + 0.003, chev.y);

        dBody -= disp;

        if (chev.y > 0.50) {
            matId = DB_MAT_CHEVRON;
        }
    }
    // Always apply conservative Lipschitz factor (accounts for muscle swells + curvature + scales)
    dBody *= 0.74;

    // 3. Swept-back overlapping dorsal spine crest & twin paraspinal armor ridges
    vec2 crest = db_sdDorsalCrest(sp, rad);

    // Smoothly weld crest roots into the dorsal spine while keeping sharp tips
    float dMerged = db_smin(dBody, crest.x, 0.009);
    float finalMat = (crest.x < dBody + 0.004) ? crest.y : matId;

    return vec2(dMerged, finalMat);
}

// ============================================================================
// STANDALONE SHOWCASE RENDERER (3/4 Hero Turnaround Studio View)
// ============================================================================


// ============================================================================
// PART 3: 100x Feature-Film Anatomical Dragon Forelegs, Hindlegs,
//         Articulated Hands/Feet & Curved Burnished Talons — Cloud Palace Dragon
// ============================================================================
// Shared Anatomical Coordinate Contract:
//   Dragon faces +Z, +Y up, bilaterally mirrored via abs(p.x).
//   Exported SDF: vec2 dl_sdDragonLimbs(vec3 p) -> vec2(dist, matId)
//   Material IDs:
//     1.0 = Pearl-ivory scaled limbs
//     3.0 = Curved burnished gold/bone talons & sleek ulnar/heel spurs
// ============================================================================

const float DL_MAT_SKIN  = 1.0;
const float DL_MAT_TALON = 3.0;

// --- Smooth & Material CSG Helpers ---
float dl_smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / max(k, 1e-5);
    return min(a, b) - h * h * k * 0.25;
}

float dl_smax(float a, float b, float k) {
    return -dl_smin(-a, -b, k);
}

vec2 dl_minMat(vec2 a, vec2 b) {
    return (a.x < b.x) ? a : b;
}

vec2 dl_sminMat(vec2 a, vec2 b, float k) {
    float d = dl_smin(a.x, b.x, k);
    float m = (a.x < b.x) ? a.y : b.y;
    return vec2(d, m);
}

// --- Stable Orthonormal Basis from Bone Axis ---
void dl_boneBasis(vec3 axis, out vec3 u, out vec3 v) {
    vec3 ref = (abs(axis.x) < 0.85) ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0);
    u = normalize(cross(ref, axis));
    v = cross(axis, u);
}

// --- Tapered Bone Capsule returning (dist, h_param) ---
vec2 dl_sdTaperCapsule(vec3 p, vec3 a, vec3 b, float r1, float r2) {
    vec3 pa = p - a;
    vec3 ba = b - a;
    float baba = max(dot(ba, ba), 1e-6);
    float h = clamp(dot(pa, ba) / baba, 0.0, 1.0);
    float r = mix(r1, r2, h);
    float d = length(pa - ba * h) - r;
    return vec2(d, h);
}

// --- Laterally-Compressed Anatomical Muscle Capsule (Lipschitz <= 1) ---
// Compresses X cross-section by xScale (> 1.0 = leaner laterally) for feline/draconic limbs.
vec2 dl_sdAnatCapsule(vec3 p, vec3 a, vec3 b, float r1, float r2, float xScale) {
    vec3 pa = p - a;
    vec3 ba = b - a;
    float baba = max(dot(ba, ba), 1e-6);
    float h = clamp(dot(pa, ba) / baba, 0.0, 1.0);
    float r = mix(r1, r2, h);
    vec3 rel = pa - ba * h;
    float xs = max(xScale, 1.0);
    float d = (length(vec3(rel.x * xs, rel.y, rel.z)) - r) / xs;
    return vec2(d, h);
}

// --- Imbricated 3D Overlapping Diamond Dragon Scales along a Bone Segment ---
// Pole-safe: smoothly fades near the bone axis cap so knees/elbows never pinch.
float dl_limbScales(vec3 p, vec3 a, vec3 b, float rings, float freq, float dirSign) {
    vec3 ba = b - a;
    float len = max(length(ba), 1e-5);
    vec3 T = ba / len;
    vec3 U, V;
    dl_boneBasis(T, U, V);
    vec3 rel = p - a;
    float axCoord = dot(rel, T);
    float uCoord = dot(rel, U);
    float vCoord = dot(rel, V);

    // Radial distance from bone axis: smoothly fade near axis poles (knee/elbow caps)
    float rad = sqrt(uCoord * uCoord + vCoord * vCoord);
    float poleFade = smoothstep(0.028, 0.078, rad);

    float ax = axCoord * freq;
    float ang = atan(vCoord, uCoord); // [-PI, PI]
    vec2 uv = vec2(ang * rings * 0.15915494, ax * dirSign);

    // Layer 1: crisp beveled overlapping diamond osteoderm scale with central keel
    vec2 g1 = fract(uv) - 0.5;
    float m1 = clamp(1.0 - (abs(g1.x) * 1.46 + max(0.0, g1.y) * 1.34 + max(0.0, -g1.y) * 0.66), 0.0, 1.0);
    float bevel1 = smoothstep(0.0, 0.34, m1) * (0.56 + 0.44 * smoothstep(-0.45, 0.35, g1.y));
    float keel1 = exp(-g1.x * g1.x * 20.0) * smoothstep(0.05, 0.45, m1) * 0.26;
    float s1 = bevel1 + keel1;

    // Layer 2 (staggered by half cell)
    vec2 g2 = fract(uv + vec2(0.5, 0.5)) - 0.5;
    float m2 = clamp(1.0 - (abs(g2.x) * 1.46 + max(0.0, g2.y) * 1.34 + max(0.0, -g2.y) * 0.66), 0.0, 1.0);
    float bevel2 = smoothstep(0.0, 0.34, m2) * (0.56 + 0.44 * smoothstep(-0.45, 0.35, g2.y));
    float keel2 = exp(-g2.x * g2.x * 20.0) * smoothstep(0.05, 0.45, m2) * 0.26;
    float s2 = bevel2 + keel2;

    return max(s1, s2) * poleFade;
}

// --- Transverse Dorsal Scutes (overlapping arched plates on wrist, metatarsal & digits) ---
float dl_dorsalScutes(vec3 p, vec3 a, vec3 b, float count) {
    vec3 ba = b - a;
    float len = max(length(ba), 1e-5);
    vec3 T = ba / len;
    float ax = dot(p - a, T) / len;
    float f = fract(ax * count);
    // Crisp overlapping plate step with beveled distal lip
    float plate = smoothstep(0.0, 0.18, f) * (1.0 - smoothstep(0.84, 1.0, f));
    float ramp = mix(0.22, 1.0, f);
    return plate * ramp;
}

// --- Analytical 3D Quadratic Bezier Curved Talon SDF ---
// Sculpted raptor/dragon claw: oval cross-section (narrower laterally),
// subtle dorsal keel, razor-sharp tapered needle point.
float dl_sdCurvedTalon(vec3 p, vec3 A, vec3 B, vec3 C, float rBase, float rTip) {
    vec3 d1 = B - A;
    vec3 d2 = A - 2.0 * B + C;

    float bestT = 0.0;
    float bestD2 = 1e9;
    for (int i = 0; i < 4; i++) {
        float ti = float(i) * 0.333333;
        vec3 pt = A + ti * (2.0 * d1 + ti * d2);
        vec3 diff = pt - p;
        float dist2 = dot(diff, diff);
        if (dist2 < bestD2) {
            bestD2 = dist2;
            bestT = ti;
        }
    }

    // 2 Newton-Raphson steps for exact closest point on Bezier curve
    float t = bestT;
    for (int j = 0; j < 2; j++) {
        vec3 pos = A + t * (2.0 * d1 + t * d2);
        vec3 vel = 2.0 * (d1 + t * d2);
        vec3 acc = 2.0 * d2;
        vec3 diff = pos - p;
        float f = dot(diff, vel);
        float fp = dot(vel, vel) + dot(diff, acc);
        t = clamp(t - f / max(fp, 1e-4), 0.0, 1.0);
    }

    vec3 pos = A + t * (2.0 * d1 + t * d2);
    vec3 vel = normalize(2.0 * (d1 + t * d2) + vec3(1e-6));
    vec3 rel = p - pos;

    // Local claw cross-section frame
    vec3 planeN = cross(B - A, C - B);
    float pnLen = length(planeN);
    vec3 lat = (pnLen > 1e-5) ? (planeN / pnLen) : normalize(cross(vel, vec3(0.0, 1.0, 0.0) + vec3(0.001)));
    vec3 curv = normalize(cross(vel, lat));

    float xLat = dot(rel, lat);
    float yCurv = dot(rel, curv);
    float zTan = dot(rel, vel);

    // Smooth curved taper down to razor needle point
    float taper = pow(max(0.0, 1.0 - t), 1.10);
    float r = mix(rTip, rBase, taper);

    // Sleek raptor oval cross-section (compressed laterally)
    vec3 scaledRel = vec3(xLat * 1.32, yCurv * 0.94, zTan);
    return (length(scaledRel) - r) * 0.75;
}

// --- Articulated 2-Phalanx Dragon Finger/Toe + Knuckles + Dorsal Scutes + Curved Talon ---
vec2 dl_sdArticulatedDigit(
    vec3 q,
    vec3 p0, vec3 p1, vec3 p2,
    float r0, float r1, float r2,
    vec3 talonMid, vec3 talonTip, float rTalon
) {
    // Conservative bounding sphere around entire digit + talon
    vec3 bCenter = (p0 + talonTip) * 0.5;
    float bRad = length(talonTip - p0) * 0.65 + r0 + 0.04;
    float dSphere = length(q - bCenter) - bRad;
    if (dSphere > 0.08) return vec2(dSphere, DL_MAT_SKIN);

    // Phalanx 1 (proximal) & Phalanx 2 (distal)
    vec2 ph1 = dl_sdTaperCapsule(q, p0, p1, r0, r1);
    vec2 ph2 = dl_sdTaperCapsule(q, p1, p2, r1 * 0.96, r2);

    // Crisp bony knuckle prominences at MCP (p0), PIP (p1), and claw sheath collar at p2
    float kn0 = length(q - p0) - r0 * 1.13;
    float kn1 = length(q - p1) - r1 * 1.20;
    float sheath = length(q - p2) - r2 * 1.18;

    float dFinger = dl_smin(ph1.x, ph2.x, 0.010);
    dFinger = dl_smin(dFinger, kn0, 0.008);
    dFinger = dl_smin(dFinger, kn1, 0.008);
    dFinger = dl_smin(dFinger, sheath, 0.007);

    // Overlapping dorsal scutes along both phalanges
    if (dFinger < 0.022) {
        float sc1 = dl_dorsalScutes(q, p0, p1, 5.0);
        float sc2 = dl_dorsalScutes(q, p1, p2, 4.0);
        float dorsalMask = smoothstep(-0.01, 0.02, (q.y - mix(p0.y, p2.y, 0.5)) * 0.35 + (q.z - p0.z) * 0.65);
        float scute = max(sc1, sc2) * (0.48 + 0.52 * dorsalMask);
        dFinger = (dFinger - scute * 0.0028) * 0.92;
    }

    // Razor-sharp curved burnished gold/amber talon emerging from claw sheath p2
    float dTalon = dl_sdCurvedTalon(q, p2, talonMid, talonTip, rTalon, 0.0012);

    return dl_minMat(vec2(dFinger, DL_MAT_SKIN), vec2(dTalon, DL_MAT_TALON));
}

// --- Dewclaw (1-Phalanx + Curved Talon) ---
vec2 dl_sdDewclaw(vec3 q, vec3 p0, vec3 p1, float r0, float r1, vec3 talonMid, vec3 talonTip, float rTalon) {
    vec3 bCenter = (p0 + talonTip) * 0.5;
    float bRad = length(talonTip - p0) * 0.68 + r0 + 0.03;
    float dSphere = length(q - bCenter) - bRad;
    if (dSphere > 0.08) return vec2(dSphere, DL_MAT_SKIN);

    vec2 ph = dl_sdTaperCapsule(q, p0, p1, r0, r1);
    float kn = length(q - p1) - r1 * 1.16;
    float dFinger = dl_smin(ph.x, kn, 0.007);
    if (dFinger < 0.018) {
        float sc = dl_dorsalScutes(q, p0, p1, 4.0);
        dFinger -= sc * 0.0020;
    }
    float dTalon = dl_sdCurvedTalon(q, p1, talonMid, talonTip, rTalon, 0.0012);
    return dl_minMat(vec2(dFinger, DL_MAT_SKIN), vec2(dTalon, DL_MAT_TALON));
}

// ============================================================================
// FORELEG SDF (q.x >= 0) — Sleek, Feline-Draconic, Zero-Bulbous Shoulder
// Shoulder (0.21, -0.04, 0.30) -> Elbow (0.29, -0.44, 0.08) -> Wrist (0.27, -0.86, 0.38)
// ============================================================================
vec2 dl_sdForeleg(vec3 q) {
    // Tight conservative sub-box for entire foreleg + articulated hand
    float dBox = sdBox(q - vec3(0.28, -0.62, 0.28), vec3(0.30, 0.74, 0.44));
    if (dBox > 0.12) return vec2(dBox, DL_MAT_SKIN);

    const vec3 P_sh = vec3(0.21, -0.04, 0.30);
    const vec3 P_el = vec3(0.29, -0.44, 0.08);
    const vec3 P_wr = vec3(0.27, -0.86, 0.38);

    // 1. Sleek Tapered Upper Arm (Humerus + Streamlined Deltoid/Tricep/Bicep)
    // Laterally compressed (xScale = 1.18) so shoulder hugs the ribcage with zero bulbous overhang!
    vec2 hum = dl_sdAnatCapsule(q, P_sh, P_el, 0.115, 0.072, 1.18);

    // Tapered deltoid crest sweeping cleanly from scapula-root into mid-humerus (NOT a round ball)
    float deltoid = dl_sdAnatCapsule(
        q,
        vec3(0.215, -0.02, 0.275),
        vec3(0.270, -0.26, 0.195),
        0.098, 0.062, 1.24
    ).x;

    // Lean anterior bicep & posterior tricep sweep into elbow
    float bicep = dl_sdAnatCapsule(
        q,
        vec3(0.235, -0.14, 0.295),
        vec3(0.282, -0.39, 0.155),
        0.066, 0.048, 1.15
    ).x;
    float tricep = dl_sdAnatCapsule(
        q,
        vec3(0.238, -0.12, 0.215),
        vec3(0.295, -0.42, 0.075),
        0.068, 0.046, 1.20
    ).x;

    float dUpper = dl_smin(hum.x, deltoid, 0.042);
    dUpper = dl_smin(dUpper, bicep, 0.028);
    dUpper = dl_smin(dUpper, tricep, 0.026);

    // Crisp bony olecranon elbow prominence
    float elbowJoint = length((q - (P_el + vec3(0.004, -0.005, -0.016))) * vec3(1.12, 1.0, 0.96)) - 0.064;
    dUpper = dl_smin(dUpper, elbowJoint, 0.020);

    // 2. Slender, Athletic Forearm: Elbow -> Wrist, r 0.070 -> 0.046
    vec2 fore = dl_sdAnatCapsule(q, P_el, P_wr, 0.070, 0.046, 1.10);
    // Subtle brachioradialis upper fullness tapering cleanly to sinewy wrist
    float foreBulge = sin(clamp(fore.y * 1.30, 0.0, 1.0) * 3.14159) * 0.011 * (1.0 - fore.y * 0.68);
    float dFore = fore.x - foreBulge;

    // Sleek flexor & extensor tendon ridges running down the forearm toward the wrist
    float foreFlexor = dl_sdTaperCapsule(
        q,
        vec3(0.304, -0.49, 0.125),
        vec3(0.280, -0.82, 0.345),
        0.044, 0.022
    ).x;
    float foreExtensor = dl_sdTaperCapsule(
        q,
        vec3(0.284, -0.50, 0.145),
        vec3(0.270, -0.84, 0.392),
        0.036, 0.021
    ).x;
    dFore = dl_smin(dFore, foreFlexor, 0.020);
    dFore = dl_smin(dFore, foreExtensor, 0.016);

    // Combine upper arm & forearm seamlessly
    float dArm = dl_smin(dUpper, dFore, 0.030);

    // Finer (~15% higher freq) 3D overlapping diamond scales fading smoothly into dorsal wrist scutes
    if (dArm < 0.035) {
        float scHum = dl_limbScales(q, P_sh, P_el, 13.0, 30.0, 1.0);
        float scForDiamond = dl_limbScales(q, P_el, P_wr, 12.0, 37.0, 1.0);
        float scWrScute = dl_dorsalScutes(q, P_el, P_wr, 13.0);

        // Smoothly transition distal forearm into transverse dorsal scutes across wrist
        float wristT = smoothstep(0.55, 0.92, fore.y);
        float dorsalFace = smoothstep(-0.025, 0.035, q.z - mix(P_el.z, P_wr.z, fore.y));
        float scFor = mix(scForDiamond, scWrScute, wristT * (0.35 + 0.55 * dorsalFace));

        float outerMask = smoothstep(0.14, 0.32, q.x) * 0.58 + 0.42;
        float blend = 1.0 - smoothstep(-0.035, 0.035, dFore - dUpper);
        float sc = mix(scHum, scFor, blend);
        float amp = mix(0.0044, 0.0036, blend) * (1.0 - wristT * 0.15);
        dArm = (dArm - sc * amp * outerMask) * 0.82;
    }

    // 3. Refined, Sleek Swept-Back Elbow Spur & Subtle Ulnar Ridge Spurs (MAT = 3.0)
    float dSpurs = dl_sdCurvedTalon(
        q,
        P_el + vec3(0.008, 0.005, -0.038),
        P_el + vec3(0.020, -0.008, -0.088),
        P_el + vec3(0.026, 0.018, -0.128),
        0.022, 0.0015
    );
    float dSpur2 = dl_sdCurvedTalon(
        q,
        mix(P_el, P_wr, 0.22) + vec3(0.026, -0.016, -0.040),
        mix(P_el, P_wr, 0.19) + vec3(0.036, -0.022, -0.074),
        mix(P_el, P_wr, 0.15) + vec3(0.040, -0.008, -0.100),
        0.015, 0.0014
    );
    float dSpur3 = dl_sdCurvedTalon(
        q,
        mix(P_el, P_wr, 0.42) + vec3(0.024, -0.015, -0.034),
        mix(P_el, P_wr, 0.39) + vec3(0.032, -0.020, -0.062),
        mix(P_el, P_wr, 0.36) + vec3(0.035, -0.010, -0.082),
        0.012, 0.0013
    );
    dSpurs = min(dSpurs, min(dSpur2, dSpur3));

    vec2 res = dl_minMat(vec2(dArm, DL_MAT_SKIN), vec2(dSpurs, DL_MAT_TALON));

    // 4. Articulated Dragon Hand & 4 Splayed Taloned Fingers
    float dHandBox = sdBox(q - vec3(0.28, -1.06, 0.46), vec3(0.22, 0.29, 0.22));
    if (dHandBox < res.x + 0.025) {
        // Sleek sculpted metacarpal palm arching forward-down from wrist (0.27, -0.86, 0.38)
        vec3 P_palm = vec3(0.274, -0.948, 0.440);
        vec2 palmSeg = dl_sdAnatCapsule(q, P_wr, P_palm, 0.045, 0.042, 1.05);
        vec3 palmRel = q - P_palm;
        float palmPad = length(palmRel * vec3(0.76, 1.18, 1.06)) - 0.045;
        float dPalm = dl_smin(palmSeg.x, palmPad, 0.016);
        if (dPalm < 0.022) {
            float scHand = dl_dorsalScutes(q, P_wr, P_palm, 5.5);
            dPalm -= scHand * 0.0028;
        }
        res = dl_sminMat(res, vec2(dPalm, DL_MAT_SKIN), 0.015);

        // Inner Finger (Index)
        vec2 f1 = dl_sdArticulatedDigit(
            q,
            vec3(0.232, -0.964, 0.466),
            vec3(0.198, -1.038, 0.514),
            vec3(0.186, -1.110, 0.518),
            0.021, 0.0165, 0.0125,
            vec3(0.180, -1.168, 0.512),
            vec3(0.188, -1.214, 0.460),
            0.0155
        );
        // Middle Finger (Longest)
        vec2 f2 = dl_sdArticulatedDigit(
            q,
            vec3(0.276, -0.966, 0.480),
            vec3(0.280, -1.052, 0.544),
            vec3(0.282, -1.136, 0.550),
            0.023, 0.018, 0.0135,
            vec3(0.283, -1.208, 0.542),
            vec3(0.276, -1.260, 0.480),
            0.0175
        );
        // Outer Finger
        vec2 f3 = dl_sdArticulatedDigit(
            q,
            vec3(0.318, -0.962, 0.462),
            vec3(0.354, -1.034, 0.506),
            vec3(0.366, -1.102, 0.508),
            0.0205, 0.016, 0.012,
            vec3(0.372, -1.160, 0.500),
            vec3(0.358, -1.202, 0.452),
            0.015
        );
        // Rear / Inner Dewclaw
        vec2 f4 = dl_sdDewclaw(
            q,
            vec3(0.232, -0.914, 0.396),
            vec3(0.196, -0.970, 0.372),
            0.0185, 0.0135,
            vec3(0.178, -1.022, 0.364),
            vec3(0.198, -1.058, 0.396),
            0.0145
        );

        vec2 fingers = dl_minMat(dl_minMat(f1, f2), dl_minMat(f3, f4));
        if (fingers.y == DL_MAT_SKIN && res.y == DL_MAT_SKIN) {
            res.x = dl_smin(res.x, fingers.x, 0.011);
        } else {
            res = dl_minMat(res, fingers);
        }
    }

    return res;
}

// ============================================================================
// HINDLEG SDF (q.x >= 0) — Lean, Powerful Feline/Draconic Laterally-Compressed Thigh
// Hip (0.22, -0.08, -0.66) -> Knee (0.36, -0.48, -0.44)
// -> Hock (0.33, -0.84, -0.78) -> Paw (0.32, -1.18, -0.54)
// ============================================================================
vec2 dl_sdHindleg(vec3 q) {
    // Tight conservative sub-box for entire hindleg + articulated foot
    float dBox = sdBox(q - vec3(0.32, -0.78, -0.60), vec3(0.32, 0.84, 0.44));
    if (dBox > 0.12) return vec2(dBox, DL_MAT_SKIN);

    const vec3 P_hip = vec3(0.22, -0.08, -0.66);
    const vec3 P_kn  = vec3(0.36, -0.48, -0.44);
    const vec3 P_hk  = vec3(0.33, -0.84, -0.78);
    const vec3 P_pw  = vec3(0.32, -1.18, -0.54);

    // 1. Lean, Powerful Feline/Draconic Thigh (Femur): r 0.145 -> 0.095
    // Laterally compressed (xScale = 1.24) so it reads as sculpted predator muscle, NOT a round ball!
    vec2 thigh = dl_sdAnatCapsule(q, P_hip, P_kn, 0.145, 0.095, 1.24);

    // Sculpted anterior quadriceps ridge sweeping from hip into patella
    float quad = dl_sdAnatCapsule(
        q,
        vec3(0.265, -0.13, -0.575),
        vec3(0.362, -0.44, -0.405),
        0.112, 0.074, 1.30
    ).x;

    // Lean hamstring/biceps femoris fullness sweeping down posterior thigh
    float ham = dl_sdAnatCapsule(
        q,
        vec3(0.245, -0.12, -0.745),
        vec3(0.345, -0.46, -0.555),
        0.108, 0.064, 1.28
    ).x;

    float dThigh = dl_smin(thigh.x, quad, 0.044);
    dThigh = dl_smin(dThigh, ham, 0.040);

    // Sculpted patella / knee cap (laterally crisp)
    float kneeCap = length((q - (P_kn + vec3(0.008, 0.006, 0.028))) * vec3(1.18, 1.0, 0.96)) - 0.072;
    dThigh = dl_smin(dThigh, kneeCap, 0.024);

    // 2. Athletic Lower Leg (Tibia + Sleek Calf Belly + Razor-Crisp Achilles Tendon)
    // Knee -> Hock: r 0.082 -> 0.052
    vec2 shin = dl_sdAnatCapsule(q, P_kn, P_hk, 0.082, 0.052, 1.15);

    // Sleek gastrocnemius calf belly in upper-back tibia
    float calf = dl_sdAnatCapsule(
        q,
        vec3(0.360, -0.52, -0.520),
        vec3(0.342, -0.68, -0.675),
        0.074, 0.044, 1.22
    ).x;

    // Taut, razor-crisp Achilles tendon cord descending from calf into back of calcaneus/hock
    // Tightly bridged to tibia so it creates a natural solid sinewy furrow with zero gap!
    float achilles = dl_sdTaperCapsule(
        q,
        vec3(0.344, -0.62, -0.640),
        vec3(0.332, -0.835, -0.812),
        0.028, 0.022
    ).x;

    float dShin = dl_smin(shin.x, calf, 0.024);
    dShin = dl_smin(dShin, achilles, 0.020);

    // Crisp bony hock / calcaneus prominence
    float hockJoint = length((q - (P_hk + vec3(0.004, 0.0, -0.022))) * vec3(1.15, 1.0, 0.95)) - 0.050;
    dShin = dl_smin(dShin, hockJoint, 0.018);

    // 3. Lean Sinewy Metatarsal Ankle/Foot: Hock -> Paw, r 0.050 -> 0.044
    vec2 meta = dl_sdAnatCapsule(q, P_hk, P_pw, 0.050, 0.044, 1.10);
    float metaTendon = dl_sdTaperCapsule(
        q,
        P_hk + vec3(0.0, -0.018, -0.020),
        P_pw + vec3(0.0, 0.010, -0.018),
        0.026, 0.021
    ).x;
    float dMeta = dl_smin(meta.x, metaTendon, 0.014);

    // Combine thigh, shin, and metatarsal seamlessly
    float dLeg = dl_smin(dThigh, dShin, 0.032);
    dLeg = dl_smin(dLeg, dMeta, 0.022);

    // Finer (~15% higher freq) 3D Overlapping Osteoderm Scales fading into Transverse Metatarsal Scutes
    if (dLeg < 0.040) {
        // Bold overlapping osteoderm scales on outer thigh
        float scThigh = dl_limbScales(q, P_hip, P_kn, 12.0, 25.0, 1.0);
        // Tighter athletic diamond scales on shin
        float scShin  = dl_limbScales(q, P_kn, P_hk, 12.0, 33.0, 1.0);
        // Transverse dorsal scutes on front of metatarsal + fine diamond scales on sides
        float scMetaSide = dl_limbScales(q, P_hk, P_pw, 10.0, 37.0, 1.0);
        float scMetaFront = dl_dorsalScutes(q, P_hk, P_pw, 10.5);
        float frontMask = smoothstep(-0.018, 0.032, q.z - mix(P_hk.z, P_pw.z, clamp((P_hk.y - q.y) / 0.34, 0.0, 1.0)));
        float scMeta = mix(scMetaSide, scMetaFront, frontMask * 0.78);

        float wShin = 1.0 - smoothstep(-0.035, 0.035, dShin - dThigh);
        float wMeta = 1.0 - smoothstep(-0.028, 0.028, dMeta - min(dThigh, dShin));
        float sc = mix(mix(scThigh, scShin, wShin), scMeta, wMeta);

        float outerArmor = smoothstep(0.18, 0.40, q.x) * (1.0 - wShin * 0.32);
        float amp = mix(0.0038, 0.0056, outerArmor) * (1.0 - wMeta * 0.28);
        dLeg = (dLeg - sc * amp) * 0.80;
    }

    // 4. Sleek Sculpted Heel / Hock Spur (MAT = 3.0)
    float dHeelSpur = dl_sdCurvedTalon(
        q,
        P_hk + vec3(0.004, -0.004, -0.036),
        P_hk + vec3(0.012, -0.024, -0.082),
        P_hk + vec3(0.016, -0.060, -0.112),
        0.020, 0.0015
    );

    vec2 res = dl_minMat(vec2(dLeg, DL_MAT_SKIN), vec2(dHeelSpur, DL_MAT_TALON));

    // 5. Articulated Dragon Foot & 4 Splayed Taloned Toes
    float dFootBox = sdBox(q - vec3(0.32, -1.37, -0.47), vec3(0.24, 0.31, 0.25));
    if (dFootBox < res.x + 0.025) {
        // Sleek sculpted foot arch / paw pad from P_pw (0.32, -1.18, -0.54)
        vec3 P_ft = vec3(0.322, -1.250, -0.486);
        vec2 ftSeg = dl_sdAnatCapsule(q, P_pw, P_ft, 0.045, 0.044, 1.06);
        vec3 ftRel = q - P_ft;
        float ftPad = length(ftRel * vec3(0.74, 1.16, 1.04)) - 0.046;
        float dFoot = dl_smin(ftSeg.x, ftPad, 0.018);
        if (dFoot < 0.022) {
            float scFt = dl_dorsalScutes(q, P_pw, P_ft, 5.0);
            dFoot -= scFt * 0.0030;
        }
        res = dl_sminMat(res, vec2(dFoot, DL_MAT_SKIN), 0.015);

        // Inner Toe
        vec2 t1 = dl_sdArticulatedDigit(
            q,
            vec3(0.274, -1.262, -0.458),
            vec3(0.238, -1.336, -0.402),
            vec3(0.226, -1.406, -0.396),
            0.0235, 0.0185, 0.014,
            vec3(0.218, -1.470, -0.402),
            vec3(0.228, -1.520, -0.458),
            0.0175
        );
        // Middle Toe (Longest & Most Powerful)
        vec2 t2 = dl_sdArticulatedDigit(
            q,
            vec3(0.322, -1.264, -0.440),
            vec3(0.325, -1.350, -0.372),
            vec3(0.327, -1.434, -0.366),
            0.026, 0.0205, 0.015,
            vec3(0.329, -1.512, -0.374),
            vec3(0.322, -1.568, -0.438),
            0.0195
        );
        // Outer Toe
        vec2 t3 = dl_sdArticulatedDigit(
            q,
            vec3(0.370, -1.260, -0.462),
            vec3(0.410, -1.332, -0.410),
            vec3(0.422, -1.400, -0.408),
            0.023, 0.018, 0.0135,
            vec3(0.430, -1.462, -0.416),
            vec3(0.416, -1.510, -0.470),
            0.017
        );
        // Rear / Inner Dewclaw (Hallux)
        vec2 t4 = dl_sdDewclaw(
            q,
            vec3(0.284, -1.206, -0.562),
            vec3(0.250, -1.266, -0.604),
            0.021, 0.0155,
            vec3(0.238, -1.328, -0.614),
            vec3(0.256, -1.370, -0.570),
            0.017
        );

        vec2 toes = dl_minMat(dl_minMat(t1, t2), dl_minMat(t3, t4));
        if (toes.y == DL_MAT_SKIN && res.y == DL_MAT_SKIN) {
            res.x = dl_smin(res.x, toes.x, 0.012);
        } else {
            res = dl_minMat(res, toes);
        }
    }

    return res;
}

// ============================================================================
// EXPORTED MASTER LIMBS SDF
// ============================================================================
vec2 dl_sdDragonLimbs(vec3 p) {
    vec3 q = vec3(abs(p.x), p.y, p.z);

    // Tight conservative global bounding-box early exit
    float dGlobal = sdBox(q - vec3(0.30, -0.76, -0.15), vec3(0.36, 0.94, 0.94));
    if (dGlobal > 0.14) return vec2(dGlobal, DL_MAT_SKIN);

    vec2 fore = dl_sdForeleg(q);
    vec2 hind = dl_sdHindleg(q);
    return dl_minMat(fore, hind);
}

// ============================================================================
// STANDALONE STUDIO SHOWCASE (640x640 Verification Renderer)
// ============================================================================

//   3.0 = curved wing-thumb claw & finger tip spurs
//   4.0 = translucent backlit golden wing membrane (patagium)
// ============================================================================

const float DW_PI = 3.14159265359;

// ---- Anatomical Keypoints (Right Wing, x >= 0; mirrored via abs(p.x)) ----
const vec3 DW_SHOULDER = vec3(0.22, 0.22, 0.16);
const vec3 DW_ELBOW    = vec3(0.68, 0.56, -0.06);
const vec3 DW_WRIST    = vec3(1.34, 1.36, 0.10);
const vec3 DW_FLANK    = vec3(0.26, -0.08, -0.52);

// Gracefully sweeping finger mid-arch waypoints (t = 0.5) & sharp tip endpoints (t = 1.0)
const vec3 DW_F1_MID = vec3(1.86, 1.56,  0.03);
const vec3 DW_F1_TIP = vec3(2.30, 1.36, -0.30);

const vec3 DW_F2_MID = vec3(1.84, 1.08, -0.20);
const vec3 DW_F2_TIP = vec3(2.14, 0.65, -0.56);

const vec3 DW_F3_MID = vec3(1.56, 0.68, -0.26);
const vec3 DW_F3_TIP = vec3(1.64, 0.14, -0.60);

const vec3 DW_F4_MID = vec3(1.18, 0.50, -0.20);
const vec3 DW_F4_TIP = vec3(1.02, -0.08, -0.50);

// ---- Quadratic Bezier passing exactly through M at t = 0.5 ----
vec3 dw_bezPos(vec3 a, vec3 m, vec3 b, float t) {
    vec3 c = 2.0 * m - 0.5 * (a + b);
    float it = 1.0 - t;
    return it * it * a + 2.0 * it * t * c + t * t * b;
}

vec3 dw_bezTan(vec3 a, vec3 m, vec3 b, float t) {
    vec3 c = 2.0 * m - 0.5 * (a + b);
    return 2.0 * (1.0 - t) * (c - a) + 2.0 * t * (b - c);
}

// ---- Smooth min & tapered bone segment ----
float dw_smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / max(k, 1e-5);
    return min(a, b) - h * h * k * 0.25;
}

float dw_sdTaperedSeg(vec3 p, vec3 a, vec3 b, float ra, float rb) {
    vec3 pa = p - a;
    vec3 ba = b - a;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
    return length(pa - ba * h) - mix(ra, rb, h);
}

// ---- Sleek Curved 3-Segment Phalanx Bone with Streamlined Condyle Swells ----
// Replaces round ball-bearing spheres with elongated, skin-wrapped anatomical
// phalanx joint swells barely 1.15x bone radius & razor-sharp curved tip spurs!
float dw_sdFingerBone(vec3 q, vec3 a, vec3 m, vec3 b, float ra, float rb, out float dClaw) {
    vec3 p1 = dw_bezPos(a, m, b, 0.36);
    vec3 p2 = dw_bezPos(a, m, b, 0.72);

    float r1 = mix(ra, rb, 0.34);
    float r2 = mix(ra, rb, 0.70);

    float d = dw_sdTaperedSeg(q, a, p1, ra, r1);
    d = dw_smin(d, dw_sdTaperedSeg(q, p1, p2, r1, r2), 0.014);
    d = dw_smin(d, dw_sdTaperedSeg(q, p2, b, r2, rb), 0.011);

    // Subtle elongated anatomical phalanx joint condyles (1.14-1.16x bone radius,
    // aligned along bone tangent and smoothly wrapped in taut leathery skin!)
    vec3 t1 = normalize(dw_bezTan(a, m, b, 0.36));
    vec3 t2 = normalize(dw_bezTan(a, m, b, 0.72));
    float k1 = dw_sdTaperedSeg(q, p1 - t1 * 0.024, p1 + t1 * 0.022, r1 * 1.15, r1 * 1.13);
    float k2 = dw_sdTaperedSeg(q, p2 - t2 * 0.018, p2 + t2 * 0.016, r2 * 1.13, r2 * 1.11);
    d = dw_smin(d, k1, 0.016);
    d = dw_smin(d, k2, 0.012);

    // Sleek gracefully hooked keratin claw spur extending past fingertip
    vec3 tanEnd = normalize(dw_bezTan(a, m, b, 1.0));
    vec3 clawMid = b + tanEnd * 0.056 + vec3(0.006, -0.016, -0.012);
    vec3 clawTip = b + tanEnd * 0.132 + vec3(-0.008, -0.048, -0.028);
    dClaw = dw_sdTaperedSeg(q, b, clawMid, rb * 1.06, rb * 0.54);
    dClaw = dw_smin(dClaw, dw_sdTaperedSeg(q, clawMid, clawTip, rb * 0.54, 0.0026), 0.004);

    return d;
}

// ---- Organic Voronoi F2-F1 Cellular Edge Distance ----
float dw_voronoiEdge(vec2 x) {
    vec2 n = floor(x);
    vec2 f = fract(x);
    float md1 = 8.0;
    float md2 = 8.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i), float(j));
            vec2 o = hash22(n + g);
            vec2 r = g + o - f;
            float d = dot(r, r);
            if (d < md1) {
                md2 = md1;
                md1 = d;
            } else if (d < md2) {
                md2 = d;
            }
        }
    }
    return sqrt(max(0.0, md2)) - sqrt(max(0.0, md1));
}

// ---- Multi-Scale Organic Branching Vein, Capillary & Elastic Pleat Network ----
// Returns vec3(primaryVein, fineCapillary, tensionPleat) in [0, 1]
vec3 dw_veinPattern(vec3 q) {
    vec2 wp = q.xy - DW_WRIST.xy;
    float ang = atan(wp.y, wp.x);
    float rad = length(wp);

    // Anisotropic radial-polar coordinates so veins & pleats sweep naturally from wrist
    vec2 dirR = wp / max(rad, 1e-4);
    vec2 dirT = vec2(-dirR.y, dirR.x);
    vec2 anisoUV = vec2(dot(wp, dirR) * 0.72, dot(wp, dirT) * 1.35);

    // Strong organic domain warp so cellular edges look like natural branching vessels
    vec2 w1 = vec2(
        fbm(q * 2.6 + vec3(1.7, 3.1, 0.5), 3, 2.05, 0.52),
        fbm(q * 2.6 + vec3(5.2, 1.3, 2.9), 3, 2.05, 0.52)
    );
    vec2 w2 = vec2(
        fbm(q * 6.8 + vec3(w1 * 1.4, 1.1), 2, 2.02, 0.50),
        fbm(q * 6.8 + vec3(w1 * 1.4 + 3.7, 2.4), 2, 2.02, 0.50)
    );

    // Primary organic vascular web (anisotropically stretched radially along wing!)
    vec2 uvPrimary = anisoUV * 4.4 + w1 * 1.05 + w2 * 0.28 + vec2(q.z * 1.1, -q.z * 0.7);
    float e1 = dw_voronoiEdge(uvPrimary);
    float v1 = 1.0 - smoothstep(0.006, 0.085, e1);

    // Secondary fine capillary web inside the glowing honey-amber cells
    vec2 uvFine = anisoUV * 11.8 + w1 * 1.65 + w2 * 0.52 + vec2(-q.z * 1.4, q.z * 1.1);
    float e2 = dw_voronoiEdge(uvFine);
    float v2 = 1.0 - smoothstep(0.005, 0.072, e2);

    // Tertiary wispy branching collagen tendrils
    float ridged = 1.0 - abs(fbm(q * 8.5 + vec3(w1 * 0.95, 0.3), 3, 2.05, 0.52));
    ridged = pow(clamp(ridged, 0.0, 1.0), 4.6);

    // Sculptural dual-axis elastic tension pleats: broad radial folds + catenary creases
    float radWave = 0.5 + 0.5 * sin(ang * 24.0 + w1.x * 2.8 + rad * 1.8);
    float arcWave = 0.5 + 0.5 * sin(rad * 14.5 + w1.y * 2.6 - ang * 3.0);
    float pleat = (radWave * 0.58 + arcWave * 0.42) * smoothstep(0.08, 0.62, rad);

    float mainVein = clamp(v1 * 0.76 + ridged * 0.34, 0.0, 1.0);
    float fineWeb  = clamp(v2 * 0.64 + ridged * 0.24, 0.0, 1.0);

    return vec3(mainVein, fineWeb, pleat);
}

// ---- Exact 2x2 Gauss-Newton Scalloped Patagium Panel with Real 3D Tension Pleats ----
float dw_sdMembranePanel(
    vec3 q,
    vec3 a0, vec3 am, vec3 a1,
    vec3 b0, vec3 bm, vec3 b1,
    float scallopDepth,
    float billowAmp
) {
    float u = 0.5;
    float v = 0.5;

    // 4 fast iterations of exact 2x2 Gauss-Newton projection onto S(u, v)
    for (int iter = 0; iter < 4; iter++) {
        vec3 pa = dw_bezPos(a0, am, a1, v);
        vec3 pb = dw_bezPos(b0, bm, b1, v);
        vec3 s  = mix(pa, pb, u);
        vec3 su = pb - pa;
        vec3 sv = mix(dw_bezTan(a0, am, a1, v), dw_bezTan(b0, bm, b1, v), u);

        vec3 r = q - s;
        float g11 = dot(su, su) + 1e-5;
        float g12 = dot(su, sv);
        float g22 = dot(sv, sv) + 1e-5;
        float rhs1 = dot(r, su);
        float rhs2 = dot(r, sv);

        float det = max(g11 * g22 - g12 * g12, 1e-7);
        float du = ( g22 * rhs1 - g12 * rhs2) / det;
        float dv = (-g12 * rhs1 + g11 * rhs2) / det;

        u = clamp(u + du, 0.0, 1.0);
        float suSin = sin(u * DW_PI);
        float vMaxIter = 1.0 - scallopDepth * pow(max(suSin, 0.0), 1.34);
        v = clamp(v + dv, 0.02, vMaxIter);
    }

    // Final evaluation on the exact projected point (u, v)
    vec3 pa = dw_bezPos(a0, am, a1, v);
    vec3 pb = dw_bezPos(b0, bm, b1, v);
    vec3 su = pb - pa;
    vec3 sv = mix(dw_bezTan(a0, am, a1, v), dw_bezTan(b0, bm, b1, v), u);

    // Consistent, non-flipping surface normal from cross(su, sv)
    vec3 crossN = cross(su, sv);
    float nLen = length(crossN);
    vec3 surfN = (nLen > 1e-5) ? (crossN / nLen) : vec3(0.0, 0.0, -1.0);

    float suSin = sin(u * DW_PI);
    float vMax = 1.0 - scallopDepth * pow(max(suSin, 0.0), 1.34);
    float vNorm = clamp(v / max(vMax, 0.05), 0.0, 1.0);
    vec3 surfBase = mix(pa, pb, u);

    // 1. Graceful 3D aerodynamic sail billow between the sweeping finger bones
    float billow = suSin * sin(vNorm * DW_PI * 0.92) * billowAmp * smoothstep(0.02, 0.24, v);

    // 2. Real 3D sculptural elastic tension pleats & catenary stretch folds!
    // Smoothly flattens onto the finger bone seams (pow 1.25) so slender bones stay 100% crisp!
    float foldEnv = pow(max(suSin, 0.0), 1.25) * smoothstep(0.05, 0.24, v) * (1.0 - 0.28 * smoothstep(0.88, 1.0, vNorm));
    float warpA = sin(surfBase.x * 4.2 + surfBase.y * 3.5 + surfBase.z * 2.2);
    float warpB = sin(surfBase.x * 8.4 - surfBase.y * 6.8 + 1.4);

    // Broad catenary folds arching across each panel parallel to scalloped trailing edge
    float catenaryFold = sin(vNorm * 10.8 - suSin * 2.4 + warpA * 0.85) * 0.58;
    // Sweeping radial tension creases fanning from wrist/bone roots out toward trailing edge
    float radialFold   = sin(u * 13.5 + sin(vNorm * 5.8 + warpA * 0.65) * 1.10) * 0.48;
    // Fine secondary leathery tension ripple
    float fineRipple   = sin(vNorm * 24.0 + u * 11.0 + warpB * 0.75) * 0.16;

    float pleat3D = (catenaryFold + radialFold + fineRipple) * 0.0135 * foldEnv;

    vec3 surfP = surfBase + surfN * (billow + pleat3D);

    // Taper membrane thickness smoothly toward fingertips & bone edges so slender phalanx bones
    // ALWAYS stay 100% crisp and proud above the membrane all the way to the claws!
    float edgeProx = min(u, 1.0 - u) * 2.0;
    float tipTaper = mix(1.0, 0.36, smoothstep(0.40, 1.0, v));
    float hemProx = smoothstep(0.85, 1.0, vNorm);
    float thick = (0.0085 + 0.0024 * hemProx) * tipTaper * mix(0.45, 1.0, smoothstep(0.0, 0.22, edgeProx));

    return length(q - surfP) - thick;
}

// ---- Fine Overlapping Pearl Dragon Scale Relief along Wing Humerus & Forearm ----
float dw_armScaleRelief(vec3 q) {
    // Project along arm diagonal for crisp overlapping teardrop-diamond pearl scales
    vec2 uv = vec2(q.x * 24.0 + q.y * 18.0, q.z * 28.0 - q.y * 12.0 + q.x * 6.0);
    vec2 row = floor(uv);
    vec2 f = fract(uv);
    if (mod(row.y, 2.0) > 0.5) f.x = fract(uv.x + 0.5);
    vec2 p = f - vec2(0.5, 0.45);
    // Overlapping teardrop-diamond scale silhouette with crisp bevel
    float d = length(p * vec2(1.15, 1.35)) + 0.18 * max(p.y, 0.0);
    float scaleDome = (1.0 - smoothstep(0.10, 0.52, d));
    float lip = smoothstep(0.0, 0.55, f.y);
    return scaleDome * (0.55 + 0.45 * lip) * 0.0034;
}

// ============================================================================
// EXPORTED SDF: vec2 dw_sdDragonWings(vec3 p)
// Returns vec2(dist, matId) with tight conservative bounding-box early exit!
// ============================================================================
vec2 dw_sdDragonWings(vec3 p) {
    vec3 q = vec3(abs(p.x), p.y, p.z);

    // Tight conservative bounding box around one mirrored wing (x in [0.06, 2.50])
    float dBox = sdBox(q - vec3(1.28, 0.74, -0.22), vec3(1.24, 1.06, 0.62));
    if (dBox > 0.08) {
        return vec2(dBox, 0.0);
    }

    // ---- 1. MUSCULAR SCALED WING ARM SKELETON (MAT = 1.0) ----
    vec3 humMid = vec3(0.45, 0.43, 0.06);
    vec3 faMid  = vec3(0.98, 0.99, 0.04);

    // Sculpted humerus (shoulder -> elbow) with streamlined deltoid taper
    float dArm = dw_sdTaperedSeg(q, DW_SHOULDER, humMid, 0.098, 0.078);
    dArm = dw_smin(dArm, dw_sdTaperedSeg(q, humMid, DW_ELBOW, 0.078, 0.058), 0.026);
    // Elongated anatomical elbow olecranon ridge (no round ball!)
    vec3 elbDir = normalize(DW_ELBOW - humMid);
    dArm = dw_smin(dArm, dw_sdTaperedSeg(q, DW_ELBOW - elbDir * 0.032, DW_ELBOW + elbDir * 0.024, 0.060, 0.054), 0.024);

    // Long sleek forearm (elbow -> high wing wrist)
    dArm = dw_smin(dArm, dw_sdTaperedSeg(q, DW_ELBOW, faMid, 0.060, 0.048), 0.022);
    dArm = dw_smin(dArm, dw_sdTaperedSeg(q, faMid, DW_WRIST, 0.048, 0.041), 0.020);
    // Streamlined anatomical wrist carpus crest (elongated along forearm -> F1)
    vec3 wrDir = normalize(DW_F1_MID - DW_WRIST);
    dArm = dw_smin(dArm, dw_sdTaperedSeg(q, DW_WRIST - wrDir * 0.025, DW_WRIST + wrDir * 0.035, 0.046, 0.042), 0.022);

    // Fine overlapping pearl dragon scales along muscular wing humerus & forearm
    if (dArm < 0.032) {
        dArm -= dw_armScaleRelief(q);
    }

    // ---- 2. CURVED WING-THUMB CLAW CROWNING WRIST APEX (MAT = 3.0) ----
    vec3 th0 = DW_WRIST + vec3(0.008, 0.026, 0.024);
    vec3 th1 = DW_WRIST + vec3(0.042, 0.086, 0.078);
    vec3 th2 = DW_WRIST + vec3(0.086, 0.112, 0.138);
    float dClaws = dw_sdTaperedSeg(q, th0, th1, 0.020, 0.011);
    dClaws = dw_smin(dClaws, dw_sdTaperedSeg(q, th1, th2, 0.011, 0.0026), 0.006);

    // ---- 3. 4 SLEEK SWEEPING ARTICULATED WING FINGERS ----
    float c1, c2, c3, c4;
    float dF1 = dw_sdFingerBone(q, DW_WRIST, DW_F1_MID, DW_F1_TIP, 0.036, 0.0110, c1);
    float dF2 = dw_sdFingerBone(q, DW_WRIST, DW_F2_MID, DW_F2_TIP, 0.031, 0.0100, c2);
    float dF3 = dw_sdFingerBone(q, DW_WRIST, DW_F3_MID, DW_F3_TIP, 0.027, 0.0095, c3);
    float dF4 = dw_sdFingerBone(q, DW_WRIST, DW_F4_MID, DW_F4_TIP, 0.024, 0.0090, c4);

    float dBones = dArm;
    dBones = dw_smin(dBones, dF1, 0.024);
    dBones = dw_smin(dBones, dF2, 0.022);
    dBones = dw_smin(dBones, dF3, 0.020);
    dBones = dw_smin(dBones, dF4, 0.018);

    dClaws = min(dClaws, min(min(c1, c2), min(c3, c4)));

    // ---- 4. SCALLOPED 3D TENSION-PLEATED WING MEMBRANE (MAT = 4.0) ----
    // Panel 1: Finger 1 <-> Finger 2
    float dM1 = dw_sdMembranePanel(
        q, DW_WRIST, DW_F1_MID, DW_F1_TIP,
           DW_WRIST, DW_F2_MID, DW_F2_TIP,
        0.31, 0.048
    );
    // Panel 2: Finger 2 <-> Finger 3
    float dM2 = dw_sdMembranePanel(
        q, DW_WRIST, DW_F2_MID, DW_F2_TIP,
           DW_WRIST, DW_F3_MID, DW_F3_TIP,
        0.32, 0.052
    );
    // Panel 3: Finger 3 <-> Finger 4
    float dM3 = dw_sdMembranePanel(
        q, DW_WRIST, DW_F3_MID, DW_F3_TIP,
           DW_WRIST, DW_F4_MID, DW_F4_TIP,
        0.31, 0.048
    );
    // Panel 4: Finger 4 <-> Forearm/Elbow/Flank
    float dM4 = dw_sdMembranePanel(
        q, DW_WRIST, DW_F4_MID, DW_F4_TIP,
           DW_WRIST, DW_ELBOW,  DW_FLANK,
        0.27, 0.042
    );
    // Leading Propatagium: taut leading skin web tucked cleanly inside inner elbow crook
    vec3 proA = mix(DW_ELBOW, DW_WRIST, 0.45) + vec3(0.0, -0.02, -0.025);
    vec3 proB = mix(DW_SHOULDER, DW_ELBOW, 0.55) + vec3(0.0, -0.02, -0.025);
    float dPro = dw_sdMembranePanel(
        q, DW_ELBOW + vec3(0.0, -0.01, -0.02), mix(DW_ELBOW, proA, 0.5) + vec3(0.0, -0.01, -0.02), proA,
           DW_ELBOW + vec3(0.0, -0.01, -0.02), mix(DW_ELBOW, proB, 0.5) + vec3(0.0, -0.01, -0.02), proB,
        0.22, -0.004
    );

    float dMem = min(min(dM1, dM2), min(dM3, dM4));
    dMem = min(dMem, dPro);

    // Raised branching vein, capillary & radial pleat 3D micro-relief on membrane
    if (dMem < 0.024) {
        vec3 vp = dw_veinPattern(q);
        dMem -= vp.x * 0.0024 + vp.y * 0.0009 + vp.z * 0.0014;
    }

    // Conservative Lipschitz factor for curved 3D tension-pleated patch
    dMem *= 0.78;

    // ---- 5. COMBINE MATERIALS ----
    vec2 res = vec2(dBones, 1.0);
    if (dClaws < res.x) res = vec2(dClaws, 3.0);
    if (dMem < res.x)   res = vec2(dMem, 4.0);

    return res;
}

// ---- Helper: Approximate Distance to Nearest Wing Bone for Thickness/SSS ----
float dw_boneProximity(vec3 q) {
    float d = dw_sdTaperedSeg(q, DW_SHOULDER, DW_ELBOW, 0.076, 0.054);
    d = min(d, dw_sdTaperedSeg(q, DW_ELBOW, DW_WRIST, 0.056, 0.039));

    d = min(d, dw_sdTaperedSeg(q, DW_WRIST, DW_F1_MID, 0.033, 0.019));
    d = min(d, dw_sdTaperedSeg(q, DW_F1_MID, DW_F1_TIP, 0.019, 0.008));

    d = min(d, dw_sdTaperedSeg(q, DW_WRIST, DW_F2_MID, 0.028, 0.016));
    d = min(d, dw_sdTaperedSeg(q, DW_F2_MID, DW_F2_TIP, 0.016, 0.007));

    d = min(d, dw_sdTaperedSeg(q, DW_WRIST, DW_F3_MID, 0.024, 0.014));
    d = min(d, dw_sdTaperedSeg(q, DW_F3_MID, DW_F3_TIP, 0.014, 0.007));

    d = min(d, dw_sdTaperedSeg(q, DW_WRIST, DW_F4_MID, 0.021, 0.012));
    d = min(d, dw_sdTaperedSeg(q, DW_F4_MID, DW_F4_TIP, 0.012, 0.007));

    return max(d, 0.0);
}

// ---- Fast Micro-Relief Heightfield for Film-Grade Membrane Bump Normals ----
float dw_membraneMicroHeight(vec3 q, vec3 vp) {
    // Combine raised veins, fine capillaries, taut pleats & fine leathery parchment grain
    float grain = fbm(q * 26.0, 2, 2.05, 0.50);
    return vp.x * 0.48 + vp.y * 0.22 + vp.z * 0.34 + grain * 0.08;
}

// ============================================================================
// EXPORTED SHADER: vec3 dw_shadeWingMembrane(vec3 p, vec3 n, vec3 v, vec3 sunDir)
// Feature-film incandescent honey-gold subsurface backlit patagium:
//   - Blazing incandescent warm gold-ivory (#FFF0C4) in thin backlit panel centers
//   - Deep honey-amber (#E29846) mid-thickness transitions
//   - Warm cinnamon-taupe (#8E6444) shaded tension pleats & bone-edge leather
//   - Crisp silhouetted branching vascular capillaries & soft leathery satin sheen
// ============================================================================
vec3 dw_shadeWingMembrane(vec3 p, vec3 n, vec3 v, vec3 sunDir) {
    vec3 q = vec3(abs(p.x), p.y, p.z);
    vec3 L = normalize(sunDir);
    vec3 V = normalize(v);
    vec3 N = normalize(n);
    if (dot(N, V) < 0.0) N = -N;

    // 1. Smooth Wide Thickness Gradient (0 right at bone -> 1 in thin glowing panel belly)
    float dBone = dw_boneProximity(q);
    float thinness = smoothstep(0.0, 0.22, dBone);

    // 2. Multi-Scale Branching Vascular Web + Crisp Micro-Bump Normal Perturbation
    vec3 vp = dw_veinPattern(q);
    float mainVein = vp.x;
    float fineWeb  = vp.y;
    float pleat    = vp.z;

    // 3-tap finite-difference bump normal for crisp raised veins & taut creases
    const float be = 0.0045;
    float h0 = dw_membraneMicroHeight(q, vp);
    float hx = dw_membraneMicroHeight(q + vec3(be, 0.0, 0.0), dw_veinPattern(q + vec3(be, 0.0, 0.0)));
    float hy = dw_membraneMicroHeight(q + vec3(0.0, be, 0.0), dw_veinPattern(q + vec3(0.0, be, 0.0)));
    float hz = dw_membraneMicroHeight(q + vec3(0.0, 0.0, be), dw_veinPattern(q + vec3(0.0, 0.0, be)));
    vec3 grad = vec3(hx - h0, hy - h0, hz - h0) / be;
    grad.x *= (p.x < 0.0 ? -1.0 : 1.0);
    grad -= N * dot(grad, N);
    vec3 Nb = normalize(N - grad * 0.0185);

    // Large organic translucent parchment thickness clouds (creates dramatic sunlit hotspots!)
    float cloud1 = 0.5 + 0.5 * fbm(q * 2.2 + vec3(2.1, 0.7, 4.3), 3, 2.02, 0.52);
    float cloud2 = 0.5 + 0.5 * fbm(q * 5.8 + vec3(0.4, 3.3, 1.8), 2, 2.04, 0.50);
    float mottle = clamp(cloud1 * 0.70 + cloud2 * 0.30, 0.0, 1.0);

    // 3. AgX-Calibrated Feature-Film Honey-Gold & Cinnamon-Taupe Parchment Palette
    // Rich saturated honey-amber midtones so AgX rolls bright hotspots into #FFF0C4
    // WITHOUT bleaching the membrane to washed-out white!
    vec3 colBoneLeather  = srgbToLinear(vec3(0.79, 0.65, 0.48)); // warm golden-taupe leather near bones
    vec3 colCinnamonFold = srgbToLinear(vec3(0.56, 0.39, 0.27)); // #8E6444 warm cinnamon-taupe shadow pleats
    vec3 colHoneyAmber   = srgbToLinear(vec3(0.89, 0.60, 0.27)); // #E29846 rich honey-amber body
    vec3 colGoldCenter   = srgbToLinear(vec3(0.98, 0.79, 0.42)); // sunlit golden-parchment core
    vec3 colVeinSienna   = srgbToLinear(vec3(0.62, 0.38, 0.18)); // crisp amber-sienna vascular capillaries

    vec3 albedo = mix(colBoneLeather, colHoneyAmber, smoothstep(0.0, 0.60, thinness));
    albedo = mix(albedo, colGoldCenter, smoothstep(0.30, 1.0, thinness) * (0.45 + 0.55 * mottle));

    // Carve warm cinnamon-taupe (#8E6444) into the recessed troughs of the tension pleats
    float foldCrease = 1.0 - smoothstep(0.15, 0.80, pleat);
    albedo = mix(albedo, colCinnamonFold, foldCrease * 0.32);

    // Silhouette branching veins & fine capillaries in warm amber-sienna
    albedo = mix(albedo, colVeinSienna, mainVein * 0.38 + fineWeb * 0.20);

    // 4. Sculpted Directional Key + 3D Tension-Pleat Relief Shading + Slate-Sky Fill
    float NdotL = dot(Nb, L);
    float wrapSun = clamp((NdotL + 0.50) / 1.50, 0.0, 1.0);
    vec3 keyDir = normalize(vec3(0.24, 0.62, 0.75));
    float keyDiff = clamp((dot(Nb, keyDir) + 0.22) / 1.22, 0.0, 1.0);

    // Dramatic warm cinnamon-taupe fold shading across the real 3D tension pleats!
    vec3 pleatShade = mix(colCinnamonFold * 0.88, vec3(1.06, 1.00, 0.92), smoothstep(0.10, 0.85, keyDiff));
    vec3 sunCol = vec3(1.18, 0.90, 0.56);
    vec3 skyFill = srgbToLinear(vec3(0.45, 0.52, 0.64)) * (0.38 + 0.62 * (Nb.y * 0.5 + 0.5));
    vec3 warmBounce = srgbToLinear(vec3(0.92, 0.64, 0.30)) * 0.24 * (0.5 - 0.5 * Nb.y);

    vec3 direct = albedo * pleatShade * (
        sunCol * wrapSun * 0.46 +
        vec3(0.56, 0.46, 0.36) * keyDiff +
        skyFill * 0.26 +
        warmBounce
    );

    // 5. BREATHTAKING INCANDESCENT HONEY-GOLD SUBSURFACE BACKLIGHTING
    // Deep saturated amber-gold energy so AgX preserves lush honey-amber (#E29846)
    // and blooms ONLY the thinnest backlit panel bellies into incandescent #FFF0C4!
    float backScatter = pow(clamp(dot(V, -L), 0.0, 1.0), 1.6);
    float backFace = clamp((-NdotL + 0.55) / 1.55, 0.0, 1.0);
    // 3D fold normal modulates backlit glow so ridges blaze and valleys stay deep honey-cinnamon
    float foldMod = 0.72 + 0.42 * smoothstep(0.15, 0.88, keyDiff) * (0.65 + 0.35 * pleat);
    float sssPower = (0.48 + 0.92 * backScatter + 0.44 * backFace) * foldMod;

    // Crisp silhouetted branching vascular capillaries inside the backlit glow!
    float veinTrans = 1.0 - (mainVein * 0.62 + fineWeb * 0.34);
    // Silky-smooth bone-to-center glow transition (0.34 baseline -> 1.0 center, no harsh stripe!)
    float sssMask = mix(0.34, 1.0, smoothstep(0.0, 0.92, thinness)) * veinTrans * (0.68 + 0.52 * mottle);
    float hotspot = smoothstep(0.38, 0.98, thinness) * smoothstep(0.42, 0.92, mottle) * veinTrans;

    // Saturated honey-amber linear SSS + selective incandescent gold-ivory hotspot bloom
    vec3 sssDeepHoney = srgbToLinear(vec3(0.94, 0.54, 0.14)) * 1.18;
    vec3 sssWarmGold  = srgbToLinear(vec3(1.00, 0.74, 0.28)) * 1.48;
    vec3 sssBlaze     = srgbToLinear(vec3(1.00, 0.90, 0.58)) * 1.85;

    vec3 sssCol = mix(sssDeepHoney, sssWarmGold, smoothstep(0.15, 0.85, thinness));
    sssCol = mix(sssCol, sssBlaze, hotspot * 0.65);
    vec3 translucency = sssCol * sssMask * sssPower;

    // 6. Soft Leathery Satin Specular along Taut Pleats & Raised Veins + Warm Golden Rim
    vec3 Hkey = normalize(keyDir + V);
    vec3 Hsun = normalize(L + V);
    float satinSpec = pow(max(dot(Nb, Hkey), 0.0), 16.0) * (0.14 + 0.14 * pleat);
    float crispSpec = pow(max(dot(Nb, Hsun), 0.0), 44.0) * (0.08 + 0.16 * mainVein);
    float fresnel = pow(1.0 - max(dot(Nb, V), 0.0), 3.0);
    vec3 rim = srgbToLinear(vec3(1.00, 0.82, 0.44)) * fresnel * (0.14 + 0.14 * thinness);

    return direct + translucency + vec3(1.05, 0.88, 0.62) * satinSpec + sunCol * crispSpec + rim;
}

// ============================================================================
// STANDALONE SHOWCASE SCENE (640x640 Hero Verification Render)
// ============================================================================

// --- PART 7: ARTICULATED DRAGON FLIGHT & LANDING RIG ---
// ============================================================================
// AUTO-GENERATED BY bake_dragon_motion.py — 120Hz Coupled Physics & Reference
// Motion Tables (120 C1-periodic Catmull-Rom knots over 20.0s, zero seam!)
// ============================================================================
const int DR_KNOTS = 120;

// Pack 0: (shFlapL, shFlapR, shSweepL, shSweepR)
const vec4 dr_tblW0[120] = vec4[120](
    vec4(+0.1671,+0.1593,+0.1192,+0.0604),
    vec4(+0.0511,+0.0374,+0.0376,-0.0223),
    vec4(-0.0647,-0.0873,+0.0405,-0.0230),
    vec4(-0.3456,-0.3579,-0.0460,-0.1015),
    vec4(-0.7675,-0.7498,-0.0688,-0.1226),
    vec4(-1.0246,-0.9827,-0.0515,-0.0990),
    vec4(-0.9598,-0.9252,+0.1799,+0.1237),
    vec4(-0.6366,-0.6275,+0.4464,+0.3739),
    vec4(-0.2222,-0.2218,+0.5176,+0.4644),
    vec4(+0.0987,+0.0985,+0.4724,+0.4233),
    vec4(+0.2239,+0.2163,+0.2938,+0.2399),
    vec4(+0.1589,+0.1475,+0.0970,+0.0466),
    vec4(+0.0441,+0.0254,+0.0278,-0.0228),
    vec4(-0.0791,-0.1064,+0.0241,-0.0272),
    vec4(-0.3820,-0.3972,-0.0645,-0.1063),
    vec4(-0.8055,-0.7901,-0.0837,-0.1226),
    vec4(-1.0377,-1.0004,-0.0576,-0.0874),
    vec4(-0.9445,-0.9177,+0.1897,+0.1489),
    vec4(-0.6023,-0.6009,+0.4426,+0.3907),
    vec4(-0.1857,-0.1913,+0.4977,+0.4655),
    vec4(+0.1232,+0.1165,+0.4396,+0.4114),
    vec4(+0.2300,+0.2158,+0.2522,+0.2203),
    vec4(+0.1525,+0.1349,+0.0610,+0.0339),
    vec4(+0.0384,+0.0128,+0.0049,-0.0226),
    vec4(-0.0954,-0.1284,-0.0067,-0.0328),
    vec4(-0.4751,-0.3009,-0.0549,-0.1103),
    vec4(-0.9360,-0.4825,+0.1813,-0.1225),
    vec4(-1.0500,-0.6390,+0.2787,-0.0734),
    vec4(-0.9918,-0.5695,+0.5353,+0.1739),
    vec4(-0.5775,-0.4791,+0.6892,+0.4056),
    vec4(-0.1515,-0.1602,+0.5682,+0.4661),
    vec4(+0.1833,+0.0754,+0.4001,+0.4661),
    vec4(+0.3952,-0.0155,+0.2041,+0.4301),
    vec4(+0.3418,-0.1173,+0.0259,+0.3685),
    vec4(+0.2466,-0.2195,-0.0147,+0.3337),
    vec4(+0.1199,-0.3430,-0.0333,+0.3114),
    vec4(-0.1688,-0.6249,-0.1134,+0.2373),
    vec4(-0.5203,-0.9491,-0.1225,+0.2297),
    vec4(-0.6690,-1.0500,-0.0655,+0.2949),
    vec4(-0.5421,-0.9692,+0.2097,+0.5506),
    vec4(-0.4163,-0.5568,+0.4338,+0.7348),
    vec4(-0.1186,-0.1201,+0.4694,+0.5669),
    vec4(+0.0997,+0.1900,+0.4867,+0.3797),
    vec4(+0.2220,+0.2118,+0.3264,+0.1784),
    vec4(+0.0915,+0.1374,+0.0731,+0.0124),
    vec4(-0.2035,+0.2143,+0.1937,-0.0207),
    vec4(-0.3370,+0.0772,+0.3045,-0.0481),
    vec4(-0.6449,-0.2140,+0.2400,-0.1162),
    vec4(-0.9874,-0.5292,+0.2299,-0.1221),
    vec4(-1.0257,-0.9263,+0.2711,-0.0389),
    vec4(-0.6929,-0.8688,+0.2895,+0.2883),
    vec4(-0.1927,-0.6403,+0.4341,+0.7333),
    vec4(+0.1491,-0.2990,+0.4636,+0.8246),
    vec4(+0.3583,-0.0838,+0.3661,+0.7145),
    vec4(+0.2960,+0.0356,+0.1582,+0.4861),
    vec4(+0.1559,-0.0323,-0.0068,+0.2190),
    vec4(+0.0477,-0.1271,-0.0350,+0.1495),
    vec4(-0.0702,-0.2234,-0.0736,+0.0939),
    vec4(-0.2230,-0.3460,-0.1316,+0.0162),
    vec4(-0.3305,-0.4254,-0.1388,-0.0145),
    vec4(-0.3637,-0.4388,-0.1406,-0.0372),
    vec4(-0.3522,-0.4156,-0.1232,-0.0312),
    vec4(-0.3239,-0.3823,-0.0593,+0.0163),
    vec4(-0.2834,-0.3415,+0.0038,+0.0651),
    vec4(-0.2134,-0.2725,+0.0505,+0.1091),
    vec4(-0.0945,-0.1524,+0.0584,+0.1188),
    vec4(+0.0547,-0.0020,+0.0412,+0.0970),
    vec4(+0.1982,+0.1402,-0.0220,+0.0261),
    vec4(+0.3016,+0.2429,-0.0891,-0.0467),
    vec4(+0.3436,+0.2848,-0.1098,-0.0756),
    vec4(+0.2929,+0.2361,-0.1119,-0.0864),
    vec4(+0.1186,+0.0708,-0.1419,-0.1220),
    vec4(-0.1115,-0.1462,-0.1470,-0.1346),
    vec4(-0.2712,-0.2962,-0.0794,-0.1289),
    vec4(-0.4164,-0.4344,-0.0337,-0.0498),
    vec4(-0.4315,-0.4457,+0.0194,+0.0182),
    vec4(-0.0380,-0.0447,+0.0719,+0.0701),
    vec4(+0.1227,+0.1894,+0.1816,+0.1084),
    vec4(-0.1396,-0.0364,+0.4607,+0.2352),
    vec4(-0.3060,-0.2670,+0.8346,+0.5466),
    vec4(-0.3402,-0.3672,+1.0879,+0.8940),
    vec4(-0.3400,-0.3600,+1.1455,+1.0805),
    vec4(-0.3400,-0.3600,+1.1416,+1.1051),
    vec4(-0.3400,-0.3600,+1.1399,+1.1006),
    vec4(-0.3400,-0.3600,+1.1400,+1.0999),
    vec4(-0.3081,-0.3412,+1.1349,+1.0990),
    vec4(+0.2521,+0.1707,+0.8457,+0.9057),
    vec4(+0.6667,+0.6420,+0.3145,+0.3859),
    vec4(+0.7188,+0.6986,+0.2000,+0.2070),
    vec4(+0.6579,+0.6380,+0.2118,+0.2097),
    vec4(-0.7587,-0.7449,+0.0639,+0.0641),
    vec4(-0.9834,-0.9627,-0.1746,-0.1723),
    vec4(-0.9665,-0.9474,-0.1645,-0.1654),
    vec4(-0.7891,-0.7783,-0.0932,-0.0898),
    vec4(-0.1742,-0.1796,+0.1360,+0.1516),
    vec4(+0.2159,+0.1973,+0.2611,+0.2879),
    vec4(+0.2000,+0.1752,+0.1102,+0.1446),
    vec4(+0.0838,+0.0535,-0.0117,+0.0282),
    vec4(-0.0225,-0.0634,-0.0090,+0.0286),
    vec4(-0.2557,-0.2920,-0.0845,-0.0382),
    vec4(-0.6710,-0.6794,-0.1223,-0.0735),
    vec4(-0.9895,-0.9687,-0.1190,-0.0692),
    vec4(-0.9993,-0.9765,+0.0604,+0.1072),
    vec4(-0.7529,-0.7513,+0.3404,+0.3589),
    vec4(-0.4073,-0.4186,+0.4620,+0.4903),
    vec4(-0.0980,-0.1086,+0.4631,+0.4927),
    vec4(+0.1149,+0.1046,+0.3979,+0.4193),
    vec4(+0.2204,+0.2059,+0.2613,+0.2696),
    vec4(+0.2212,+0.2031,+0.1135,+0.1143),
    vec4(+0.1430,+0.1232,+0.0070,+0.0029),
    vec4(+0.0490,+0.0240,-0.0062,-0.0225),
    vec4(-0.0548,-0.0864,+0.0078,-0.0201),
    vec4(-0.3124,-0.3335,-0.0699,-0.0989),
    vec4(-0.7330,-0.7217,-0.0850,-0.1226),
    vec4(-1.0138,-0.9725,-0.0642,-0.1079),
    vec4(-0.9753,-0.9339,+0.1582,+0.0986),
    vec4(-0.6711,-0.6528,+0.4434,+0.3554),
    vec4(-0.2591,-0.2549,+0.5320,+0.4627),
    vec4(+0.0755,+0.0777,+0.4892,+0.4339),
    vec4(+0.2194,+0.2152,+0.3187,+0.2594)
);

// Pack 1: (elFlapL, elFlapR, elSweepL, elSweepR)
const vec4 dr_tblW1[120] = vec4[120](
    vec4(+0.2205,+0.2145,+0.1192,+0.0604),
    vec4(+0.1045,+0.0940,+0.0376,-0.0223),
    vec4(-0.0101,-0.0293,+0.0405,-0.0230),
    vec4(-0.1948,-0.2149,-0.0460,-0.1015),
    vec4(-0.5778,-0.5750,-0.0688,-0.1226),
    vec4(-0.9504,-0.9165,-0.0515,-0.0990),
    vec4(-1.0896,-1.0410,+0.4849,+0.3968),
    vec4(-1.0303,-0.9944,+0.9648,+0.8923),
    vec4(-0.6562,-0.6555,+1.0360,+0.9828),
    vec4(-0.2296,-0.2297,+0.8005,+0.7454),
    vec4(+0.1245,+0.1255,+0.3171,+0.2545),
    vec4(+0.2175,+0.2076,+0.0970,+0.0466),
    vec4(+0.0950,+0.0801,+0.0278,-0.0228),
    vec4(-0.0187,-0.0432,+0.0241,-0.0272),
    vec4(-0.2209,-0.2448,-0.0645,-0.1063),
    vec4(-0.6193,-0.6188,-0.0837,-0.1226),
    vec4(-0.9771,-0.9464,-0.0576,-0.0874),
    vec4(-1.1012,-1.0575,+0.5282,+0.4530),
    vec4(-1.0114,-0.9856,+0.9610,+0.9091),
    vec4(-0.6169,-0.6233,+1.0161,+0.9839),
    vec4(-0.1889,-0.1946,+0.7414,+0.7058),
    vec4(+0.1527,+0.1471,+0.2522,+0.2203),
    vec4(+0.2153,+0.1988,+0.0610,+0.0339),
    vec4(+0.0872,+0.0659,+0.0049,-0.0226),
    vec4(-0.0277,-0.0587,-0.0067,-0.0328),
    vec4(-0.2563,-0.2562,-0.0549,-0.1103),
    vec4(-0.7741,-0.3576,+0.1813,-0.1225),
    vec4(-1.0569,-0.5950,+0.2787,-0.0734),
    vec4(-1.1383,-0.6997,+0.9057,+0.5080),
    vec4(-1.0242,-0.7735,+1.2076,+0.9240),
    vec4(-0.5781,-0.5728,+1.0866,+0.9845),
    vec4(-0.1349,-0.1825,+0.6748,+0.7324),
    vec4(+0.2717,+0.0251,+0.2041,+0.4301),
    vec4(+0.4044,-0.0668,+0.0259,+0.3685),
    vec4(+0.2881,-0.1784,-0.0147,+0.3337),
    vec4(+0.1864,-0.2812,-0.0333,+0.3114),
    vec4(-0.0175,-0.4820,-0.1134,+0.2373),
    vec4(-0.3733,-0.8150,-0.1225,+0.2297),
    vec4(-0.6423,-1.0491,-0.0655,+0.2949),
    vec4(-0.7375,-1.1322,+0.6103,+0.9137),
    vec4(-0.6875,-1.0236,+0.9522,+1.2532),
    vec4(-0.5257,-0.5496,+0.9781,+1.0781),
    vec4(-0.1549,-0.0926,+0.7340,+0.6176),
    vec4(+0.1470,+0.2078,+0.3264,+0.1784),
    vec4(+0.1903,+0.1812,+0.0731,+0.0124),
    vec4(-0.0494,+0.1461,+0.1937,-0.0207),
    vec4(-0.2764,+0.1562,+0.3045,-0.0481),
    vec4(-0.4894,-0.0648,+0.2400,-0.1162),
    vec4(-0.8477,-0.4030,+0.2299,-0.1221),
    vec4(-1.0604,-0.6905,+0.3054,-0.0080),
    vec4(-1.0517,-1.0678,+0.7186,+0.6791),
    vec4(-0.6197,-1.0278,+0.9525,+1.2517),
    vec4(-0.2274,-0.6937,+0.9535,+1.3166),
    vec4(+0.1225,-0.3191,+0.5855,+0.9237),
    vec4(+0.3609,-0.0556,+0.1582,+0.4861),
    vec4(+0.2241,+0.0288,-0.0068,+0.2190),
    vec4(+0.0873,-0.0868,-0.0350,+0.1495),
    vec4(-0.0144,-0.1795,-0.0736,+0.0939),
    vec4(-0.1553,-0.2921,-0.1316,+0.0162),
    vec4(-0.2938,-0.4000,-0.1388,-0.0145),
    vec4(-0.3595,-0.4418,-0.1406,-0.0372),
    vec4(-0.3621,-0.4293,-0.1232,-0.0312),
    vec4(-0.3671,-0.4236,+0.1239,+0.1792),
    vec4(-0.4569,-0.4990,+0.4374,+0.4603),
    vec4(-0.4942,-0.5436,+0.5689,+0.6275),
    vec4(-0.3998,-0.4598,+0.5768,+0.6372),
    vec4(-0.2175,-0.2741,+0.3536,+0.4025),
    vec4(+0.0708,+0.0185,-0.0145,+0.0261),
    vec4(+0.2722,+0.2140,-0.0891,-0.0467),
    vec4(+0.3361,+0.2772,-0.1098,-0.0756),
    vec4(+0.3300,+0.2719,-0.1119,-0.0864),
    vec4(+0.2107,+0.1580,-0.1419,-0.1220),
    vec4(-0.0104,-0.0510,-0.1470,-0.1346),
    vec4(-0.2203,-0.2044,-0.0794,-0.1289),
    vec4(-0.3921,-0.4081,+0.1026,+0.0730),
    vec4(-0.5015,-0.5153,+0.0239,+0.0226),
    vec4(-0.2480,-0.2585,+0.0880,+0.0701),
    vec4(+0.0778,+0.1373,+0.3705,+0.1520),
    vec4(-0.1574,+0.0442,+0.9723,+0.5059),
    vec4(-0.5769,-0.3906,+1.6316,+1.1507),
    vec4(-0.7552,-0.7046,+1.9864,+1.7396),
    vec4(-0.7644,-0.7898,+2.0455,+1.9805),
    vec4(-0.7594,-0.7806,+2.0416,+2.0051),
    vec4(-0.7600,-0.7796,+2.0399,+2.0006),
    vec4(-0.7600,-0.7800,+2.0400,+1.9999),
    vec4(-0.7547,-0.7784,+1.9930,+1.9918),
    vec4(-0.3666,-0.4876,+1.2302,+1.4487),
    vec4(+0.4881,+0.3749,+0.3236,+0.4440),
    vec4(+0.7483,+0.7300,+0.2000,+0.2070),
    vec4(+0.7128,+0.6946,+0.2118,+0.2097),
    vec4(-0.0122,-0.0187,+0.0639,+0.0641),
    vec4(-1.0364,-1.0138,-0.0239,-0.0384),
    vec4(-1.1722,-1.1355,+0.3508,+0.3138),
    vec4(-1.1607,-1.1427,+0.4252,+0.4286),
    vec4(-0.7218,-0.7211,+0.5485,+0.5628),
    vec4(-0.0075,-0.0174,+0.3784,+0.3945),
    vec4(+0.2483,+0.2269,+0.1102,+0.1446),
    vec4(+0.1430,+0.1153,-0.0117,+0.0282),
    vec4(+0.0230,-0.0132,-0.0090,+0.0286),
    vec4(-0.1284,-0.1699,-0.0845,-0.0382),
    vec4(-0.4746,-0.4979,-0.1223,-0.0735),
    vec4(-0.8810,-0.8716,-0.1190,-0.0692),
    vec4(-1.0660,-1.0367,+0.2723,+0.2957),
    vec4(-1.0768,-1.0470,+0.8558,+0.8382),
    vec4(-0.8164,-0.8223,+0.9804,+1.0087),
    vec4(-0.4660,-0.4793,+0.9622,+0.9941),
    vec4(-0.1542,-0.1632,+0.7137,+0.7285),
    vec4(+0.0976,+0.0903,+0.3637,+0.3615),
    vec4(+0.2313,+0.2166,+0.1135,+0.1143),
    vec4(+0.1887,+0.1692,+0.0070,+0.0029),
    vec4(+0.0886,+0.0665,-0.0062,-0.0225),
    vec4(-0.0042,-0.0335,+0.0078,-0.0201),
    vec4(-0.1725,-0.2013,-0.0699,-0.0989),
    vec4(-0.5395,-0.5445,-0.0850,-0.1226),
    vec4(-0.9267,-0.8965,-0.0642,-0.1079),
    vec4(-1.0805,-1.0297,+0.4283,+0.3398),
    vec4(-1.0470,-1.0007,+0.9618,+0.8738),
    vec4(-0.6959,-0.6876,+1.0504,+0.9811),
    vec4(-0.2686,-0.2673,+0.8431,+0.7830),
    vec4(+0.0978,+0.1016,+0.3690,+0.3002)
);

// Pack 2: (wrFlapL, wrFlapR, tipWhipL, tipWhipR)
const vec4 dr_tblW2[120] = vec4[120](
    vec4(+0.2124,+0.2154,-0.2181,-0.2268),
    vec4(+0.2285,+0.2206,+0.1454,+0.1559),
    vec4(+0.0615,+0.0473,+0.2579,+0.2687),
    vec4(-0.0773,-0.0986,+0.1856,+0.1892),
    vec4(-0.3212,-0.3362,+0.2842,+0.2742),
    vec4(-0.7369,-0.7228,+0.4238,+0.3923),
    vec4(-1.0847,-1.0382,+0.2665,+0.2377),
    vec4(-1.2973,-1.2331,+0.0717,+0.0647),
    vec4(-1.1613,-1.1368,-0.2003,-0.1600),
    vec4(-0.6934,-0.6994,-0.4213,-0.3937),
    vec4(-0.1432,-0.1412,-0.4149,-0.4295),
    vec4(+0.2323,+0.2320,-0.1860,-0.1912),
    vec4(+0.2180,+0.2058,+0.1708,+0.1837),
    vec4(+0.0499,+0.0309,+0.2526,+0.2633),
    vec4(-0.0900,-0.1163,+0.1857,+0.1883),
    vec4(-0.3540,-0.3722,+0.3030,+0.2914),
    vec4(-0.7780,-0.7660,+0.4249,+0.3924),
    vec4(-1.1161,-1.0722,+0.2484,+0.2207),
    vec4(-1.3093,-1.2520,+0.0522,+0.0495),
    vec4(-1.1311,-1.1170,-0.2309,-0.1881),
    vec4(-0.6425,-0.6550,-0.4331,-0.4097),
    vec4(-0.0922,-0.0953,-0.4068,-0.4232),
    vec4(+0.2521,+0.2446,-0.1530,-0.1558),
    vec4(+0.2086,+0.1897,+0.1946,+0.2078),
    vec4(+0.0398,+0.0143,+0.2473,+0.2574),
    vec4(-0.1043,-0.1354,+0.1886,+0.1891),
    vec4(-0.4339,-0.2986,+0.3618,+0.2103),
    vec4(-0.9279,-0.4538,+0.4717,+0.1943),
    vec4(-1.1850,-0.6999,+0.1637,+0.1850),
    vec4(-1.3448,-0.9346,+0.0092,+0.1445),
    vec4(-1.1214,-0.9708,-0.2525,-0.0287),
    vec4(-0.5871,-0.6316,-0.4570,-0.3285),
    vec4(-0.0063,-0.1165,-0.4249,-0.4231),
    vec4(+0.4045,+0.0594,-0.1983,-0.0451),
    vec4(+0.4097,-0.0930,+0.1619,+0.2801),
    vec4(+0.2497,-0.2297,+0.2532,+0.2019),
    vec4(+0.1146,-0.3481,+0.1968,+0.1473),
    vec4(-0.1408,-0.5980,+0.2999,+0.2967),
    vec4(-0.5032,-0.9350,+0.3584,+0.3427),
    vec4(-0.7847,-1.1710,+0.1917,+0.1550),
    vec4(-0.9535,-1.3357,+0.0443,+0.0450),
    vec4(-0.8849,-1.1107,-0.1208,-0.2462),
    vec4(-0.5729,-0.5432,-0.2866,-0.4903),
    vec4(-0.0714,+0.0337,-0.3891,-0.4213),
    vec4(+0.2421,+0.2753,-0.1608,-0.0483),
    vec4(+0.1522,+0.1778,+0.2235,+0.2456),
    vec4(-0.1508,+0.1490,+0.3611,+0.1176),
    vec4(-0.3690,+0.0983,+0.2527,+0.1078),
    vec4(-0.6214,-0.1792,+0.2712,+0.3404),
    vec4(-0.9670,-0.5250,+0.3175,+0.3560),
    vec4(-1.1895,-0.9481,+0.1398,+0.3030),
    vec4(-1.1550,-1.3188,-0.1210,+0.2049),
    vec4(-0.6938,-1.1815,-0.4265,-0.2064),
    vec4(-0.2255,-0.7134,-0.3709,-0.4525),
    vec4(+0.2162,-0.2131,-0.2621,-0.3766),
    vec4(+0.3756,+0.0465,+0.0073,-0.0766),
    vec4(+0.1863,+0.0168,+0.2800,+0.1817),
    vec4(+0.0312,-0.1252,+0.1992,+0.2157),
    vec4(-0.0714,-0.2291,+0.1363,+0.1622),
    vec4(-0.2133,-0.3398,+0.2086,+0.1842),
    vec4(-0.3358,-0.4300,+0.2107,+0.1739),
    vec4(-0.3754,-0.4491,+0.0874,+0.0661),
    vec4(-0.3780,-0.4383,-0.0126,-0.0185),
    vec4(-0.5105,-0.5487,+0.0874,+0.0752),
    vec4(-0.6963,-0.7250,+0.1478,+0.1437),
    vec4(-0.7059,-0.7598,-0.0146,+0.0090),
    vec4(-0.5395,-0.6017,-0.1778,-0.1697),
    vec4(-0.1914,-0.2428,-0.2940,-0.3076),
    vec4(+0.1860,+0.1338,-0.2525,-0.2539),
    vec4(+0.3366,+0.2774,-0.0065,+0.0034),
    vec4(+0.3516,+0.2921,+0.1103,+0.1148),
    vec4(+0.3003,+0.2435,+0.1574,+0.1522),
    vec4(+0.1371,+0.0883,+0.2603,+0.2506),
    vec4(-0.1020,-0.1256,+0.2853,+0.2575),
    vec4(-0.3251,-0.3162,+0.1641,+0.1388),
    vec4(-0.5023,-0.5120,+0.0743,+0.0951),
    vec4(-0.4628,-0.4789,-0.0901,-0.0779),
    vec4(-0.1143,-0.1111,-0.3156,-0.3358),
    vec4(+0.0744,+0.1907,-0.1293,-0.2278),
    vec4(-0.3492,-0.0779,+0.4253,+0.3044),
    vec4(-0.8935,-0.6357,+0.4885,+0.5253),
    vec4(-1.1342,-1.0336,+0.1099,+0.2706),
    vec4(-1.1567,-1.1657,-0.1103,-0.0225),
    vec4(-1.1395,-1.1684,-0.0671,-0.0873),
    vec4(-1.1382,-1.1588,+0.0117,-0.0227),
    vec4(-1.1287,-1.1560,+0.0085,+0.0134),
    vec4(-0.9029,-1.0044,-0.1948,-0.1254),
    vec4(-0.0817,-0.2555,-0.6500,-0.6257),
    vec4(+0.7095,+0.6257,-0.5945,-0.6500),
    vec4(+0.8190,+0.8157,+0.0801,+0.0001),
    vec4(+0.5851,+0.5748,+0.4431,+0.4638),
    vec4(-0.4551,-0.4519,+0.6500,+0.6500),
    vec4(-1.3504,-1.3084,+0.6500,+0.6203),
    vec4(-1.4843,-1.4441,-0.1247,-0.1240),
    vec4(-1.2680,-1.2574,-0.3838,-0.3527),
    vec4(-0.5854,-0.5891,-0.5839,-0.5708),
    vec4(+0.1726,+0.1604,-0.5246,-0.5235),
    vec4(+0.3025,+0.2777,+0.0815,+0.0886),
    vec4(+0.1043,+0.0729,+0.3571,+0.3647),
    vec4(-0.0408,-0.0803,+0.2076,+0.2135),
    vec4(-0.2401,-0.2783,+0.2239,+0.2186),
    vec4(-0.6343,-0.6468,+0.4078,+0.3798),
    vec4(-1.0136,-0.9920,+0.3203,+0.2879),
    vec4(-1.2617,-1.2134,+0.1137,+0.0975),
    vec4(-1.2495,-1.2243,-0.1086,-0.0804),
    vec4(-0.9109,-0.9248,-0.3251,-0.2882),
    vec4(-0.5054,-0.5212,-0.3203,-0.3240),
    vec4(-0.1237,-0.1275,-0.2378,-0.2569),
    vec4(+0.1734,+0.1682,-0.1509,-0.1502),
    vec4(+0.2565,+0.2391,+0.0344,+0.0492),
    vec4(+0.1619,+0.1404,+0.1738,+0.1800),
    vec4(+0.0469,+0.0223,+0.1455,+0.1487),
    vec4(-0.0598,-0.0905,+0.1337,+0.1368),
    vec4(-0.2898,-0.3132,+0.2905,+0.2813),
    vec4(-0.7001,-0.6926,+0.4405,+0.4084),
    vec4(-1.0583,-1.0142,+0.2838,+0.2509),
    vec4(-1.2850,-1.2153,+0.0826,+0.0690),
    vec4(-1.1893,-1.1529,-0.1720,-0.1359),
    vec4(-0.7431,-0.7433,-0.4069,-0.3724),
    vec4(-0.1925,-0.1901,-0.4225,-0.4317)
);

// Pack 3: (fanL, fanR, chestHeaveY, pelvisRollLag)
const vec4 dr_tblBody[120] = vec4[120](
    vec4(+0.9649,+1.0123,+0.0098,+0.0169),
    vec4(+0.9904,+1.0362,+0.0118,+0.0158),
    vec4(+0.9835,+1.0305,+0.0057,+0.0147),
    vec4(+1.0204,+1.0632,+0.0192,+0.0142),
    vec4(+1.0472,+1.0909,+0.0788,+0.0139),
    vec4(+1.0230,+1.0617,+0.1281,+0.0135),
    vec4(+0.8778,+0.9292,+0.0548,+0.0130),
    vec4(+0.5804,+0.6493,-0.1371,+0.0125),
    vec4(+0.5002,+0.5434,-0.3192,+0.0119),
    vec4(+0.5636,+0.6033,-0.3520,+0.0114),
    vec4(+0.7936,+0.8406,-0.2195,+0.0108),
    vec4(+0.9790,+1.0193,-0.0209,+0.0102),
    vec4(+0.9976,+1.0353,+0.1092,+0.0095),
    vec4(+0.9944,+1.0315,+0.1320,+0.0089),
    vec4(+1.0360,+1.0675,+0.1874,+0.0082),
    vec4(+1.0599,+1.0911,+0.3068,+0.0075),
    vec4(+1.0306,+1.0559,+0.2944,+0.0069),
    vec4(+0.8662,+0.9057,+0.0811,+0.0062),
    vec4(+0.5777,+0.6286,-0.1895,+0.0055),
    vec4(+0.5173,+0.5429,-0.3607,+0.0048),
    vec4(+0.5962,+0.6191,-0.3540,+0.0041),
    vec4(+0.8362,+0.8653,-0.1994,+0.0034),
    vec4(+1.0039,+1.0248,-0.0011,+0.0027),
    vec4(+1.0158,+1.0343,+0.1156,+0.0020),
    vec4(+1.0160,+1.0330,+0.1329,+0.0013),
    vec4(+1.0263,+1.0716,+0.1973,+0.3635),
    vec4(+0.8315,+1.0909,+0.3141,+0.3149),
    vec4(+0.7577,+1.0498,+0.2821,+0.1002),
    vec4(+0.5791,+0.8809,+0.0562,+0.0242),
    vec4(+0.3839,+0.6103,-0.2110,-0.1841),
    vec4(+0.4691,+0.5430,-0.3678,-0.2549),
    vec4(+0.6386,+0.5772,-0.3448,-0.2815),
    vec4(+0.8834,+0.6935,-0.1812,-0.3136),
    vec4(+1.0274,+0.7410,+0.0145,-0.1373),
    vec4(+1.0316,+0.7424,+0.1198,-0.0671),
    vec4(+1.0333,+0.7479,+0.1345,-0.0655),
    vec4(+1.0774,+0.7883,+0.2082,-0.0951),
    vec4(+1.0916,+0.8020,+0.3201,-0.0990),
    vec4(+1.0478,+0.7553,+0.2681,-0.0974),
    vec4(+0.8383,+0.5670,+0.0309,-0.0961),
    vec4(+0.5759,+0.3791,-0.2316,+0.1691),
    vec4(+0.5417,+0.4770,-0.3733,+0.3675),
    vec4(+0.5655,+0.6616,-0.3344,+0.2470),
    vec4(+0.7894,+0.9133,-0.1628,-0.1625),
    vec4(+0.9876,+1.0320,+0.0293,+0.0811),
    vec4(+0.8536,+1.0322,+0.1231,+0.4111),
    vec4(+0.7458,+1.0372,+0.1368,+0.1857),
    vec4(+0.7893,+1.0787,+0.2196,+0.0773),
    vec4(+0.8031,+1.0887,+0.3245,+0.0722),
    vec4(+0.7821,+1.0363,+0.2523,-0.2816),
    vec4(+0.7782,+0.7712,+0.0054,-0.6020),
    vec4(+0.5751,+0.3943,-0.2511,-0.3142),
    vec4(+0.5469,+0.3675,-0.3773,-0.0579),
    vec4(+0.6771,+0.4233,-0.3229,-0.0413),
    vec4(+0.9312,+0.6631,-0.1443,+0.0704),
    vec4(+1.0394,+0.8612,+0.0431,+0.0178),
    vec4(+1.0397,+0.8933,+0.1255,-0.0604),
    vec4(+1.0498,+0.9216,+0.1376,-0.0705),
    vec4(+1.0797,+0.9728,+0.2162,-0.0595),
    vec4(+1.0859,+1.0032,+0.3284,-0.0517),
    vec4(+1.0816,+1.0169,+0.3423,-0.0488),
    vec4(+1.0700,+1.0208,+0.2299,-0.0468),
    vec4(+1.0522,+1.0156,+0.0551,-0.0438),
    vec4(+1.0107,+0.9839,-0.1211,-0.0396),
    vec4(+0.9775,+0.9515,-0.2699,-0.0342),
    vec4(+0.9735,+0.9452,-0.3593,-0.0278),
    vec4(+0.9869,+0.9609,-0.3378,-0.0203),
    vec4(+1.0334,+1.0117,-0.1965,-0.0118),
    vec4(+1.0681,+1.0483,-0.0071,-0.0026),
    vec4(+1.0707,+1.0542,+0.1116,+0.0065),
    vec4(+1.0701,+1.0575,+0.1313,+0.0144),
    vec4(+1.0784,+1.0688,+0.1930,+0.0198),
    vec4(+1.0824,+1.0767,+0.3115,+0.0217),
    vec4(+1.0481,+1.0735,+0.2870,-0.0763),
    vec4(+1.0375,+1.0453,+0.0792,-0.1291),
    vec4(+1.0132,+1.0144,-0.0650,-0.0368),
    vec4(+1.0096,+1.0094,-0.0545,+0.0081),
    vec4(+1.0002,+1.0002,-0.0121,+0.0099),
    vec4(+0.9856,+0.9995,+0.0062,+0.0027),
    vec4(+0.8569,+0.9663,+0.0057,-0.0006),
    vec4(+0.5899,+0.7918,+0.0014,-0.0007),
    vec4(+0.3316,+0.5088,-0.0006,-0.0002),
    vec4(+0.2209,+0.2833,-0.0006,+0.0001),
    vec4(+0.2167,+0.2151,-0.0002,+0.0001),
    vec4(+0.2201,+0.2183,+0.0001,+0.0000),
    vec4(+0.2503,+0.2293,+0.0001,-0.0000),
    vec4(+0.5892,+0.4925,+0.0000,-0.0000),
    vec4(+0.8660,+0.8309,-0.0000,-0.0000),
    vec4(+0.8290,+0.8321,+0.0000,+0.0000),
    vec4(+0.8121,+0.8131,+0.0098,-0.0006),
    vec4(+0.9281,+0.9274,+0.1762,-0.0069),
    vec4(+1.0896,+1.0886,+0.4017,-0.0120),
    vec4(+1.0862,+1.0870,+0.3008,-0.0147),
    vec4(+1.0325,+1.0307,+0.0535,-0.0166),
    vec4(+0.8274,+0.8150,-0.1380,-0.0178),
    vec4(+0.7767,+0.7564,-0.1964,-0.0183),
    vec4(+0.9762,+0.9478,-0.0915,-0.0181),
    vec4(+1.0363,+1.0009,+0.0606,-0.0172),
    vec4(+1.0275,+0.9913,+0.1213,-0.0158),
    vec4(+1.0536,+1.0131,+0.1595,-0.0139),
    vec4(+1.0897,+1.0490,+0.2759,-0.0116),
    vec4(+1.0786,+1.0355,+0.3232,-0.0090),
    vec4(+0.9776,+0.9436,+0.1621,-0.0062),
    vec4(+0.6892,+0.6852,-0.1060,-0.0034),
    vec4(+0.5452,+0.5238,-0.3166,-0.0004),
    vec4(+0.5504,+0.5256,-0.3864,+0.0024),
    vec4(+0.6361,+0.6194,-0.3251,+0.0052),
    vec4(+0.8102,+0.8068,-0.1943,+0.0079),
    vec4(+0.9805,+0.9805,-0.0501,+0.0105),
    vec4(+1.0287,+1.0306,+0.0669,+0.0132),
    vec4(+1.0211,+1.0312,+0.1185,+0.0159),
    vec4(+1.0118,+1.0298,+0.1145,+0.0190),
    vec4(+1.0386,+1.0603,+0.1600,+0.0224),
    vec4(+1.0595,+1.0902,+0.2866,+0.0261),
    vec4(+1.0320,+1.0671,+0.3045,+0.0295),
    vec4(+0.8970,+0.9511,+0.1235,+0.0303),
    vec4(+0.5894,+0.6722,-0.0890,+0.0238),
    vec4(+0.4880,+0.5447,-0.1700,+0.0037),
    vec4(+0.5451,+0.5892,-0.1159,+0.0045),
    vec4(+0.7645,+0.8158,-0.0313,+0.0148)
);

// Pack 4: (neckYaw, neckPitchBob, tail1X, tail1Y)
const vec4 dr_tblSp0[120] = vec4[120](
    vec4(+0.0665,+0.0026,+0.0482,-0.2736),
    vec4(+0.0663,-0.0082,-0.1552,-0.3551),
    vec4(+0.0658,-0.0050,-0.3079,-0.1934),
    vec4(+0.0652,-0.0023,-0.2621,+0.0509),
    vec4(+0.0644,-0.0113,-0.1117,+0.2021),
    vec4(+0.0634,-0.0342,+0.0212,+0.1739),
    vec4(+0.0621,-0.0428,+0.0923,+0.0601),
    vec4(+0.0607,-0.0037,+0.1185,+0.0699),
    vec4(+0.0590,+0.0708,+0.1253,+0.2709),
    vec4(+0.0572,+0.1267,+0.1205,+0.4755),
    vec4(+0.0553,+0.1201,+0.0992,+0.4298),
    vec4(+0.0532,+0.0579,+0.0567,+0.0985),
    vec4(+0.0509,-0.0142,-0.0052,-0.2855),
    vec4(+0.0486,-0.0503,-0.0795,-0.4266),
    vec4(+0.0461,-0.0549,-0.1581,-0.2763),
    vec4(+0.0435,-0.0775,-0.2334,-0.1269),
    vec4(+0.0409,-0.1115,-0.2992,-0.1760),
    vec4(+0.0382,-0.0898,-0.3500,-0.2052),
    vec4(+0.0354,-0.0008,-0.3810,+0.0299),
    vec4(+0.0326,+0.0955,-0.3892,+0.4085),
    vec4(+0.0298,+0.1405,-0.3733,+0.6049),
    vec4(+0.0268,+0.1170,-0.3338,+0.4399),
    vec4(+0.0239,+0.0484,-0.2735,+0.0267),
    vec4(+0.0235,-0.0208,-0.1968,-0.3463),
    vec4(+0.1937,-0.0514,-0.1094,-0.4290),
    vec4(+0.3668,-0.0553,-0.0607,-0.2468),
    vec4(+0.3840,-0.0809,-0.3933,-0.1151),
    vec4(+0.3565,-0.1127,-0.6940,-0.1841),
    vec4(+0.2311,-0.0839,-0.7078,-0.1988),
    vec4(+0.0246,+0.0087,-0.5541,+0.0610),
    vec4(-0.1874,+0.1023,-0.2037,+0.4386),
    vec4(-0.3505,+0.1411,+0.3496,+0.6060),
    vec4(-0.3814,+0.1121,+0.9231,+0.4094),
    vec4(-0.3658,+0.0414,+1.1847,-0.0137),
    vec4(-0.3583,-0.0255,+1.0765,-0.3684),
    vec4(-0.3589,-0.0521,+0.8475,-0.4200),
    vec4(-0.3600,-0.0562,+0.6854,-0.2275),
    vec4(-0.3602,-0.0845,+0.6147,-0.1145),
    vec4(-0.3600,-0.1134,+0.5814,-0.1931),
    vec4(-0.2600,-0.0774,+0.5463,-0.1870),
    vec4(+0.0058,+0.0183,+0.5072,+0.0953),
    vec4(+0.1955,+0.1086,+0.2472,+0.4669),
    vec4(+0.1277,+0.1411,-0.3929,+0.6031),
    vec4(+0.1305,+0.1067,-0.8785,+0.3763),
    vec4(+0.3103,+0.0344,-0.6949,-0.0534),
    vec4(+0.3807,-0.0298,-0.5603,-0.3874),
    vec4(+0.3711,-0.0526,-0.7035,-0.4087),
    vec4(+0.3595,-0.0574,-0.7936,-0.2091),
    vec4(+0.2042,-0.0882,-0.7344,-0.1159),
    vec4(-0.1986,-0.1134,-0.6030,-0.2013),
    vec4(-0.3985,-0.0704,-0.0768,-0.1725),
    vec4(-0.3901,+0.0277,+0.8860,+0.1305),
    vec4(-0.3611,+0.1144,+1.3988,+0.4931),
    vec4(-0.3274,+0.1406,+1.3317,+0.5969),
    vec4(-0.2806,+0.1011,+1.0619,+0.3415),
    vec4(-0.2704,+0.0273,+0.8634,-0.0923),
    vec4(-0.2704,-0.0368,+0.7735,-0.4037),
    vec4(-0.2670,-0.0662,+0.7308,-0.3976),
    vec4(-0.2610,-0.0894,+0.6743,-0.1992),
    vec4(-0.2544,-0.1448,+0.5972,-0.1266),
    vec4(-0.2472,-0.2073,+0.5209,-0.2478),
    vec4(-0.2388,-0.2262,+0.4596,-0.3188),
    vec4(-0.2286,-0.1933,+0.4110,-0.1539),
    vec4(-0.2164,-0.1352,+0.3657,+0.1691),
    vec4(-0.2015,-0.0758,+0.3185,+0.4540),
    vec4(-0.1838,-0.0285,+0.2720,+0.5828),
    vec4(-0.1627,-0.0085,+0.2340,+0.5339),
    vec4(-0.1385,-0.0309,+0.2112,+0.3165),
    vec4(-0.1115,-0.0915,+0.2037,-0.0154),
    vec4(-0.0829,-0.1577,+0.2062,-0.3162),
    vec4(-0.0547,-0.1899,+0.2128,-0.3953),
    vec4(+0.0405,-0.1947,+0.2197,-0.2416),
    vec4(+0.1513,-0.2196,+0.2262,-0.1231),
    vec4(+0.0498,-0.2519,-0.0038,-0.1883),
    vec4(+0.0039,-0.2477,-0.1218,-0.1565),
    vec4(+0.0173,-0.2424,+0.0518,+0.1199),
    vec4(+0.0078,-0.1948,+0.1739,+0.2987),
    vec4(-0.0260,-0.1558,+0.1367,+0.2851),
    vec4(-0.0614,-0.1311,+0.0160,+0.1881),
    vec4(-0.0913,-0.0552,-0.0939,+0.0630),
    vec4(-0.1165,+0.0054,-0.1574,-0.0301),
    vec4(-0.1367,+0.0087,-0.1839,-0.0412),
    vec4(-0.1512,+0.0003,-0.1891,-0.0106),
    vec4(-0.1592,-0.0012,-0.1776,+0.0104),
    vec4(-0.1753,+0.0149,-0.1466,+0.0077),
    vec4(-0.2590,+0.0723,-0.0952,-0.0407),
    vec4(-0.3369,+0.0626,-0.0290,-0.1584),
    vec4(-0.3350,+0.0044,+0.0419,-0.2651),
    vec4(-0.3022,+0.0205,+0.1071,-0.2664),
    vec4(-0.2432,+0.1843,+0.1447,-0.0849),
    vec4(-0.1029,+0.2283,+0.1355,+0.1280),
    vec4(-0.0131,+0.0840,+0.1716,+0.0904),
    vec4(-0.0152,-0.0967,+0.2674,-0.2223),
    vec4(-0.0355,-0.1049,+0.3537,-0.3049),
    vec4(-0.0463,-0.0019,+0.3909,-0.0231),
    vec4(-0.0515,+0.0697,+0.3826,+0.2997),
    vec4(-0.0554,+0.0702,+0.3469,+0.3603),
    vec4(-0.0582,+0.0176,+0.2955,+0.1304),
    vec4(-0.0593,-0.0346,+0.2315,-0.1253),
    vec4(-0.0584,-0.0521,+0.1564,-0.1391),
    vec4(-0.0558,-0.0685,+0.0749,-0.0074),
    vec4(-0.0515,-0.1050,-0.0059,+0.0037),
    vec4(-0.0458,-0.1053,-0.0781,-0.0427),
    vec4(-0.0388,-0.0328,-0.1353,+0.1198),
    vec4(-0.0309,+0.0671,-0.1737,+0.4896),
    vec4(-0.0221,+0.1322,-0.1945,+0.7852),
    vec4(-0.0128,+0.1395,-0.2021,+0.7737),
    vec4(-0.0030,+0.1033,-0.2011,+0.4710),
    vec4(+0.0071,+0.0500,-0.1936,+0.0669),
    vec4(+0.0176,-0.0007,-0.1789,-0.2574),
    vec4(+0.0285,-0.0357,-0.1548,-0.4096),
    vec4(+0.0401,-0.0457,-0.1201,-0.3617),
    vec4(+0.0525,-0.0443,-0.0758,-0.1822),
    vec4(+0.0653,-0.0675,-0.0273,-0.0808),
    vec4(+0.0769,-0.1073,+0.0159,-0.1732),
    vec4(+0.0824,-0.0968,+0.0450,-0.2353),
    vec4(+0.0750,-0.0219,+0.0585,-0.0412),
    vec4(+0.0655,+0.0502,+0.0677,+0.2439),
    vec4(+0.0645,+0.0652,+0.0882,+0.2878),
    vec4(+0.0659,+0.0347,+0.0903,+0.0286)
);

// Pack 5: (tail2X, tail2Y, 0.0, 0.0)
const vec4 dr_tblSp1[120] = vec4[120](
    vec4(+0.3200,+0.4220,+0.0000,+0.0000),
    vec4(+0.1907,-0.3088,+0.0000,+0.0000),
    vec4(-0.2199,-0.9950,+0.0000,+0.0000),
    vec4(-0.7127,-1.1274,+0.0000,+0.0000),
    vec4(-0.9710,-0.6195,+0.0000,+0.0000),
    vec4(-0.8356,+0.1596,+0.0000,+0.0000),
    vec4(-0.4097,+0.7039,+0.0000,+0.0000),
    vec4(+0.0660,+0.7902,+0.0000,+0.0000),
    vec4(+0.3962,+0.6394,+0.0000,+0.0000),
    vec4(+0.5215,+0.6242,+0.0000,+0.0000),
    vec4(+0.4923,+0.8120,+0.0000,+0.0000),
    vec4(+0.3923,+0.8596,+0.0000,+0.0000),
    vec4(+0.2795,+0.4021,+0.0000,+0.0000),
    vec4(+0.1700,-0.4820,+0.0000,+0.0000),
    vec4(+0.0534,-1.2364,+0.0000,+0.0000),
    vec4(-0.0846,-1.3364,+0.0000,+0.0000),
    vec4(-0.2470,-0.8406,+0.0000,+0.0000),
    vec4(-0.4222,-0.2530,+0.0000,+0.0000),
    vec4(-0.5897,+0.1362,+0.0000,+0.0000),
    vec4(-0.7271,+0.4819,+0.0000,+0.0000),
    vec4(-0.8169,+0.9526,+0.0000,+0.0000),
    vec4(-0.8493,+1.3385,+0.0000,+0.0000),
    vec4(-0.8217,+1.2079,+0.0000,+0.0000),
    vec4(-0.7375,+0.3917,+0.0000,+0.0000),
    vec4(-0.6044,-0.7395,+0.0000,+0.0000),
    vec4(-0.4343,-1.4893,+0.0000,+0.0000),
    vec4(-0.3332,-1.4199,+0.0000,+0.0000),
    vec4(-0.5725,-0.7701,+0.0000,+0.0000),
    vec4(-1.1006,-0.1348,+0.0000,+0.0000),
    vec4(-1.5235,+0.2305,+0.0000,+0.0000),
    vec4(-1.5056,+0.5429,+0.0000,+0.0000),
    vec4(-0.8870,+0.9853,+0.0000,+0.0000),
    vec4(+0.2930,+1.3295,+0.0000,+0.0000),
    vec4(+1.7237,+1.1428,+0.0000,+0.0000),
    vec4(+2.8333,+0.2878,+0.0000,+0.0000),
    vec4(+3.1498,-0.8289,+0.0000,+0.0000),
    vec4(+2.6763,-1.5110,+0.0000,+0.0000),
    vec4(+1.8332,-1.3715,+0.0000,+0.0000),
    vec4(+1.1009,-0.7029,+0.0000,+0.0000),
    vec4(+0.7268,-0.0931,+0.0000,+0.0000),
    vec4(+0.6790,+0.2540,+0.0000,+0.0000),
    vec4(+0.7557,+0.5767,+0.0000,+0.0000),
    vec4(+0.5643,+1.0270,+0.0000,+0.0000),
    vec4(-0.2475,+1.3407,+0.0000,+0.0000),
    vec4(-1.3896,+1.0912,+0.0000,+0.0000),
    vec4(-2.0772,+0.1875,+0.0000,+0.0000),
    vec4(-2.1086,-0.9189,+0.0000,+0.0000),
    vec4(-1.8546,-1.5330,+0.0000,+0.0000),
    vec4(-1.6106,-1.3238,+0.0000,+0.0000),
    vec4(-1.4189,-0.6378,+0.0000,+0.0000),
    vec4(-1.1710,-0.0523,+0.0000,+0.0000),
    vec4(-0.4663,+0.2797,+0.0000,+0.0000),
    vec4(+0.9566,+0.6133,+0.0000,+0.0000),
    vec4(+2.5408,+1.0680,+0.0000,+0.0000),
    vec4(+3.4359,+1.3464,+0.0000,+0.0000),
    vec4(+3.3172,+1.0330,+0.0000,+0.0000),
    vec4(+2.5251,+0.0850,+0.0000,+0.0000),
    vec4(+1.6519,-1.0050,+0.0000,+0.0000),
    vec4(+1.1050,-1.5550,+0.0000,+0.0000),
    vec4(+0.9485,-1.3052,+0.0000,+0.0000),
    vec4(+1.0164,-0.6592,+0.0000,+0.0000),
    vec4(+1.1063,-0.2068,+0.0000,+0.0000),
    vec4(+1.1018,-0.0994,+0.0000,+0.0000),
    vec4(+0.9874,-0.0176,+0.0000,+0.0000),
    vec4(+0.8050,+0.3536,+0.0000,+0.0000),
    vec4(+0.6052,+0.9654,+0.0000,+0.0000),
    vec4(+0.4232,+1.4739,+0.0000,+0.0000),
    vec4(+0.2780,+1.5329,+0.0000,+0.0000),
    vec4(+0.1792,+1.0097,+0.0000,+0.0000),
    vec4(+0.1289,+0.0511,+0.0000,+0.0000),
    vec4(+0.1205,-0.9462,+0.0000,+0.0000),
    vec4(+0.1422,-1.4822,+0.0000,+0.0000),
    vec4(+0.1815,-1.2965,+0.0000,+0.0000),
    vec4(+0.2106,-0.6588,+0.0000,+0.0000),
    vec4(+0.0654,-0.1036,+0.0000,+0.0000),
    vec4(-0.1428,+0.1742,+0.0000,+0.0000),
    vec4(-0.1418,+0.3746,+0.0000,+0.0000),
    vec4(+0.0681,+0.5778,+0.0000,+0.0000),
    vec4(+0.2622,+0.6563,+0.0000,+0.0000),
    vec4(+0.2549,+0.5239,+0.0000,+0.0000),
    vec4(+0.0446,+0.2243,+0.0000,+0.0000),
    vec4(-0.2361,-0.0893,+0.0000,+0.0000),
    vec4(-0.4465,-0.2503,+0.0000,+0.0000),
    vec4(-0.5205,-0.2130,+0.0000,+0.0000),
    vec4(-0.4691,-0.0683,+0.0000,+0.0000),
    vec4(-0.3408,+0.0495,+0.0000,+0.0000),
    vec4(-0.1828,+0.0302,+0.0000,+0.0000),
    vec4(-0.0245,-0.1705,+0.0000,+0.0000),
    vec4(+0.1203,-0.4574,+0.0000,+0.0000),
    vec4(+0.2352,-0.6220,+0.0000,+0.0000),
    vec4(+0.2578,-0.4928,+0.0000,+0.0000),
    vec4(+0.1925,-0.0489,+0.0000,+0.0000),
    vec4(+0.1705,+0.3422,+0.0000,+0.0000),
    vec4(+0.2933,+0.2660,+0.0000,+0.0000),
    vec4(+0.5403,-0.0636,+0.0000,+0.0000),
    vec4(+0.8000,-0.1170,+0.0000,+0.0000),
    vec4(+0.9618,+0.2320,+0.0000,+0.0000),
    vec4(+0.9802,+0.5717,+0.0000,+0.0000),
    vec4(+0.8760,+0.4441,+0.0000,+0.0000),
    vec4(+0.7004,-0.1095,+0.0000,+0.0000),
    vec4(+0.4990,-0.5753,+0.0000,+0.0000),
    vec4(+0.2969,-0.5781,+0.0000,+0.0000),
    vec4(+0.1029,-0.2488,+0.0000,+0.0000),
    vec4(-0.0793,+0.1358,+0.0000,+0.0000),
    vec4(-0.2420,+0.5686,+0.0000,+0.0000),
    vec4(-0.3736,+1.1555,+0.0000,+0.0000),
    vec4(-0.4652,+1.7457,+0.0000,+0.0000),
    vec4(-0.5169,+1.9367,+0.0000,+0.0000),
    vec4(-0.5379,+1.4444,+0.0000,+0.0000),
    vec4(-0.5400,+0.3936,+0.0000,+0.0000),
    vec4(-0.5295,-0.7550,+0.0000,+0.0000),
    vec4(-0.5043,-1.5042,+0.0000,+0.0000),
    vec4(-0.4555,-1.5745,+0.0000,+0.0000),
    vec4(-0.3744,-1.0380,+0.0000,+0.0000),
    vec4(-0.2604,-0.3226,+0.0000,+0.0000),
    vec4(-0.1268,+0.0943,+0.0000,+0.0000),
    vec4(+0.0031,+0.1598,+0.0000,+0.0000),
    vec4(+0.1093,+0.2294,+0.0000,+0.0000),
    vec4(+0.1914,+0.5027,+0.0000,+0.0000),
    vec4(+0.2646,+0.7004,+0.0000,+0.0000)
);

// Exact C1-periodic Catmull-Rom cubic spline evaluator!
vec4 dr_catmullRom(vec4 p0, vec4 p1, vec4 p2, vec4 p3, float u) {
    float u2 = u * u;
    float u3 = u2 * u;
    return 0.5 * ((2.0 * p1) + (-p0 + p2) * u
        + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2
        + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3);
}

void dr_sampleBakedMotion(float t, out vec4 w0, out vec4 w1, out vec4 w2, out vec4 body, out vec4 sp0, out vec4 sp1) {
    float f = fract(t / 20.0) * float(DR_KNOTS);
    int i1 = int(floor(f));
    float u = f - float(i1);
    int i0 = (i1 + DR_KNOTS - 1) % DR_KNOTS;
    int i2 = (i1 + 1) % DR_KNOTS;
    int i3 = (i1 + 2) % DR_KNOTS;
    w0   = dr_catmullRom(dr_tblW0[i0],   dr_tblW0[i1],   dr_tblW0[i2],   dr_tblW0[i3],   u);
    w1   = dr_catmullRom(dr_tblW1[i0],   dr_tblW1[i1],   dr_tblW1[i2],   dr_tblW1[i3],   u);
    w2   = dr_catmullRom(dr_tblW2[i0],   dr_tblW2[i1],   dr_tblW2[i2],   dr_tblW2[i3],   u);
    body = dr_catmullRom(dr_tblBody[i0], dr_tblBody[i1], dr_tblBody[i2], dr_tblBody[i3], u);
    sp0  = dr_catmullRom(dr_tblSp0[i0],  dr_tblSp0[i1],  dr_tblSp0[i2],  dr_tblSp0[i3],  u);
    sp1  = dr_catmullRom(dr_tblSp1[i0],  dr_tblSp1[i1],  dr_tblSp1[i2],  dr_tblSp1[i3],  u);
}

// ============================================================================
// PART 7: 35-BONE PARAMETRIC FK/IK SKELETAL CLOUD PALACE DRAGON RIG
// ============================================================================
// Pure procedural GLSL ES 3.00 — ZERO rigid-body domain-warp faking!
// Every limb, wing, neck, spine, and tail segment is driven by LIVE 3D SKELETAL
// BONE JOINT POSITIONS computed ONCE per frame (zero per-march-step IK cost):
//   - Spine/Neck/Tail (7 bones): Skull -> MidNeck -> LowNeck -> Chest -> Pelvis
//     -> TailMid -> TailTip driving db_sampleSpine() Bezier control points live!
//   - Forelegs L & R (4 bones x 2 = 8 bones): Shoulder -> Elbow -> Wrist -> Hand/Fingers
//     with REAL 2-bone analytical IK when planted on the marble bridge deck,
//     sharp 100-deg flight tuck, and spreading/curling talons!
//   - Hindlegs L & R (4 bones x 2 = 8 bones): Hip -> Knee -> Hock -> Paw/Toes
//     with REAL 3-bone feline/draconic Z-spring folding during compression & crouch,
//     explosive uncoil & delayed toe peel!
//   - Wings L & R (6 bones x 2 = 12 bones): Shoulder -> Elbow -> Wrist -> 4 fanning/
//     folding Wing Fingers (F1..F4) with elbow recovery fold, umbrella fan collapse,
//     distal whip lag, and live stretched patagium membrane panels!
// ============================================================================

const float DR_SCALE      = 0.86;
const float DR_LOOP_SEC   = 20.0;
const float DR_Z_PERCH    = 38.8;  // Mid-span between lantern posts at z=36.0 and z=42.0
const float DR_HEAD_PITCH = -0.22;

// Dragon Material IDs (non-overlapping with City materials 1..8)
const float DR_MAT_SCALES   = 11.0;
const float DR_MAT_CHEVRON  = 12.0;
const float DR_MAT_KERATIN  = 13.0;
const float DR_MAT_MEMBRANE = 14.0;
const float DR_MAT_EYE      = 15.0;

// --- Measured Periodic C1 Wingbeat Cycle (from fluid-wing-cycle.glsl) -------
void dr_fluidWingCycle(float phase, out vec2 angle, out vec2 radiansPerCycle) {
    const float w = 6.28318530718;
    float th = fract(phase) * w;
    float c1 = cos(th),        s1 = sin(th);
    float c2 = cos(2.0 * th),  s2 = sin(2.0 * th);
    float c3 = cos(3.0 * th),  s3 = sin(3.0 * th);
    float c4 = cos(4.0 * th),  s4 = sin(4.0 * th);

    angle = vec2(-0.394919, -0.402759)
          + vec2( 0.755447,  0.727319) * c1 + vec2(-0.089098, -0.097499) * s1
          + vec2(-0.146246, -0.130306) * c2 + vec2(-0.025852, -0.032989) * s2
          + vec2(-0.004056, -0.008074) * c3 + vec2(-0.030972, -0.026853) * s3
          + vec2( 0.005689,  0.006378) * c4 + vec2(-0.003382, -0.002016) * s4;

    radiansPerCycle = w * (
            vec2(-0.755447, -0.727319) * s1 + vec2(-0.089098, -0.097499) * c1
      + 2.0 * (vec2( 0.146246,  0.130306) * s2 + vec2(-0.025852, -0.032989) * c2)
      + 3.0 * (vec2( 0.004056,  0.008074) * s3 + vec2(-0.030972, -0.026853) * c3)
      + 4.0 * (vec2(-0.005689, -0.006378) * s4 + vec2(-0.003382, -0.002016) * c4)
    );
}

float dr_ease(float a, float b, float x) {
    float t = clamp((x - a) / max(b - a, 1e-4), 0.0, 1.0);
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

float dr_window(float a, float b, float c, float d, float x) {
    return dr_ease(a, b, x) * (1.0 - dr_ease(c, d, x));
}

// ============================================================================
// LIVE 35-BONE SKELETON GLOBALS (computed ONCE per frame before raymarching!)
// ============================================================================
vec3  gDrRootPos;
mat3  gDrWorldToLcl;
float gDrPerchWeight;
float gDrBreath;
float gDrBoundR;

// 1. Live 7-Bone Spine, Neck & Whip Tail Control Points (gSpA0..gSpC4 declared above db_sampleSpine!)
vec3  gDrHeadPosLive;      // Live skull root following animated neck tip gSpA0!
float gDrHeadYaw;
float gDrHeadPitch;
float gDrPelvisRoll;

// 2. Live 4-Bone Foreleg Skeletons (Left & Right in mirrored x >= 0 limb space!)
vec3  gFL_sh, gFL_el, gFL_wr; float gFL_handAng, gFL_curl;
vec3  gFR_sh, gFR_el, gFR_wr; float gFR_handAng, gFR_curl;

// 3. Live 4-Bone Hindleg Skeletons (Left & Right in mirrored x >= 0 limb space!)
vec3  gHL_hip, gHL_kn, gHL_hk, gHL_pw; float gHL_footAng, gHL_curl;
vec3  gHR_hip, gHR_kn, gHR_hk, gHR_pw; float gHR_footAng, gHR_curl;

// 4. Live 6-Bone Wing Skeletons (Left & Right in mirrored x >= 0 wing space!)
// Each wing: Shoulder -> Elbow -> Wrist -> 4 articulated fanning/folding fingers (Mid + Tip)
vec3  gWL_sh, gWL_el, gWL_wr, gWL_fl;
vec3  gWL_f1m, gWL_f1t, gWL_f2m, gWL_f2t, gWL_f3m, gWL_f3t, gWL_f4m, gWL_f4t;
vec3  gWL_bMin, gWL_bMax;

vec3  gWR_sh, gWR_el, gWR_wr, gWR_fl;
vec3  gWR_f1m, gWR_f1t, gWR_f2m, gWR_f2t, gWR_f3m, gWR_f3t, gWR_f4m, gWR_f4t;
vec3  gWR_bMin, gWR_bMax;

// ============================================================================
// EXACT 2-BONE ANALYTICAL IK SOLVER (Sagittal YZ plane, preserves bone lengths!)
// ============================================================================
// bendSign = -1.0 bends mid-joint toward -Z (foreleg elbow / hindleg hock)
// bendSign = +1.0 bends mid-joint toward +Z (hindleg knee)
vec3 dr_solve2BoneIK(vec3 root, vec3 target, float L1, float L2, float bendSign, float midX) {
    vec2 d = target.yz - root.yz;
    float dist = length(d);
    float maxReach = (L1 + L2) * 0.992;
    float minReach = abs(L1 - L2) + 0.06;
    float cDist = clamp(dist, minReach, maxReach);
    vec2 dir = (dist > 1e-4) ? (d / dist) : vec2(-1.0, 0.0);
    // Law of cosines for exact joint angle
    float cosA = clamp((L1 * L1 + cDist * cDist - L2 * L2) / (2.0 * L1 * cDist), -1.0, 1.0);
    float sinA = sqrt(max(0.0, 1.0 - cosA * cosA));
    // Perpendicular vector in YZ plane pointing toward +Z when dir points -Y
    vec2 perp = vec2(-dir.y, dir.x);
    if (perp.y * bendSign < 0.0) perp = -perp;
    vec2 midYZ = root.yz + dir * (L1 * cosA) + perp * (L1 * sinA);
    return vec3(midX, midYZ.x, midYZ.y);
}

// ============================================================================
// WORLD ROUTE & KINEMATICS (EXACT C2 match across 20s and 40s boundaries!)
// ============================================================================
vec3 dr_evalRoutePos(float t, bool isLandingPass) {
    float zBase = 11.65 + t * 2.4;
    float cxBase = bridgeCenterX(zBase);

    if (!isLandingPass) {
        float env = dr_window(0.0, 2.6, 17.4, 20.0, t);
        float sTurn = (sin(t * (TAU / 20.0)) * 3.4 + sin(t * (TAU / 10.0)) * 1.2) * env;
        float x = cxBase + 4.0 + sTurn;
        float y = 4.4 + (1.25 * sin(t * (TAU / 20.0) - 0.5) + 0.30 * sin(t * (TAU / 5.0))) * env;
        return vec3(x, y, zBase);
    }

    float wToPerch   = dr_ease(8.2, 12.45, t);
    float wFromPerch = dr_ease(14.70, 19.55, t);
    float wPerchHold = wToPerch * (1.0 - wFromPerch);

    float sBank1 = dr_window(4.1, 5.9, 6.2, 8.2, t);
    float sBank2 = dr_window(5.8, 7.2, 7.5, 9.0, t);
    float cruiseEnv = dr_window(0.0, 1.8, 18.2, 20.0, t);

    // Subtle Newton's-3rd-law vertical chest heave opposite the wingbeat!
    float beatHeave = 0.22 * sin(t * (TAU * 0.55) + 0.8) * cruiseEnv;
    float skyX = cxBase + 4.0 + 3.1 * sBank1 - 1.55 * sBank2;
    float skyY = 4.4 + beatHeave + 1.05 * sBank1 + 1.25 * dr_window(15.0, 17.4, 17.6, 19.8, t);

    float perchX = bridgeCenterX(DR_Z_PERCH);
    vec3 perchPos = vec3(perchX, 1.05, DR_Z_PERCH);

    vec3 skyPos = vec3(skyX, skyY, zBase);
    vec3 pos = mix(skyPos, perchPos, wPerchHold);

    // Braking flare loft before touchdown
    float flareArc = sin(dr_ease(8.6, 12.25, t) * PI);
    pos.y += 0.60 * flareArc * (1.0 - dr_ease(11.3, 12.35, t));

    // Deep readable landing weight compression (12.12..13.28s) -> CoM drops 0.19m into flexed elbows/knees!
    float landComp = sin(dr_ease(12.12, 13.28, t) * PI);
    pos.y -= 0.19 * landComp;
    pos.z += 0.06 * sin(dr_ease(12.12, 13.15, t) * PI);

    // Deep readable Sit-Back & Loaded Power Coil (14.00..14.66s) -> sits low on haunches (-0.28m) to gather power!
    float crouchDip = sin(dr_ease(14.00, 14.66, t) * PI);
    pos.y -= 0.28 * crouchDip;
    pos.z -= 0.12 * crouchDip;

    // Explosive upward & forward leg uncoil clearing rails BEFORE first power downstroke!
    float launchSpring = dr_ease(14.58, 15.22, t) * (1.0 - dr_ease(16.5, 19.0, t));
    pos.y += 1.55 * launchSpring;

    return pos;
}

vec3 dr_evalRouteWrapped(float tLocal, float cycleNum, bool forceLanding) {
    float c = cycleNum;
    float t = tLocal;
    float zShift = 0.0;
    if (t < 0.0) {
        t += DR_LOOP_SEC;
        c -= 1.0;
        zShift = -LOOP_LEN;
    } else if (t >= DR_LOOP_SEC) {
        t -= DR_LOOP_SEC;
        c += 1.0;
        zShift = LOOP_LEN;
    }
    bool isLand = forceLanding || (mod(c, 2.0) < 0.5);
    return dr_evalRoutePos(t, isLand) + vec3(0.0, 0.0, zShift);
}

void dr_evalKinematics(float tLocal, float cycleNum, bool forceLanding,
                       out vec3 pos, out vec3 vel, out float latAcc, out float bankRoll) {
    float dt = 0.08;
    pos = dr_evalRouteWrapped(tLocal, cycleNum, forceLanding);
    vec3 pPrev = dr_evalRouteWrapped(tLocal - dt, cycleNum, forceLanding);
    vec3 pNext = dr_evalRouteWrapped(tLocal + dt, cycleNum, forceLanding);
    vel = (pNext - pPrev) / (2.0 * dt);
    vec3 acc = (pNext - 2.0 * pos + pPrev) / (dt * dt);

    float tMod = mod(tLocal + DR_LOOP_SEC, DR_LOOP_SEC);
    bool isLand = forceLanding || (mod(cycleNum, 2.0) < 0.5);
    float wPerch = isLand ? dr_window(11.95, 12.45, 14.65, 15.10, tMod) : 0.0;

    float spd = length(vel);
    vec3 fwd = (spd > 0.15) ? (vel / spd) : vec3(0.0, 0.0, 1.0);
    vec3 right0 = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
    latAcc = dot(acc, right0);
    bankRoll = clamp(-latAcc * 0.23, -0.62, 0.62) * (1.0 - wPerch);
}

float dr_wingClock(float t, bool isLanding) {
    float phase = t * 0.55;
    if (isLanding) {
        float flareSlow = dr_window(9.2, 11.0, 12.2, 13.8, t);
        float launchBoost = dr_window(14.5, 15.3, 16.8, 18.8, t);
        phase += -0.22 * flareSlow + 0.18 * launchBoost;
    }
    return phase;
}

// ============================================================================
// TRUE 6-BONE FK WING SKELETON BUILDER (Shoulder -> Elbow -> Wrist -> 4 Fingers!)
// ============================================================================
void dr_evalWingDrivers(float tLocal, float cycleNum, bool forceLanding,
                        out vec2 shFlap, out vec2 shVel, out vec2 shSweep, out vec2 wFold) {
    float t = mod(tLocal + DR_LOOP_SEC, DR_LOOP_SEC);
    float c = cycleNum + floor(tLocal / DR_LOOP_SEC);
    bool isLand = forceLanding || (mod(c, 2.0) < 0.5);

    float clk = dr_wingClock(t, isLand);
    vec2 cycAng, cycVel;
    dr_fluidWingCycle(clk, cycAng, cycVel);

    vec2 flap = cycAng * 0.80;
    vec2 vel  = cycVel * 0.80 * 0.55;

    // Reference: bat-wing-reorientation.mp4 — asymmetric wing folding drives body roll!
    // Inner wing folds sharply at elbow/wrist while outer wing stays extended at 100% span!
    vec3 pTmp, vTmp;
    float latAcc, bankRoll;
    dr_evalKinematics(tLocal, cycleNum, forceLanding, pTmp, vTmp, latAcc, bankRoll);
    float bankEnv = clamp(abs(bankRoll) * 1.55, 0.0, 1.0);
    vec2 bankAsym = vec2(bankRoll * 0.48, -bankRoll * 0.48);
    flap = mix(flap, flap * 0.84 + bankAsym, bankEnv * 0.70);

    vec2 sweep = vec2(0.08 + 0.10 * bankEnv);
    // Asymmetric bank fold: right bank (+bankRoll) folds right wing (y) more; left bank folds left wing (x)
    vec2 fold  = vec2(clamp(-bankRoll * 0.72, 0.0, 0.45), clamp(bankRoll * 0.72, 0.0, 0.45));

    if (isLand) {
        float wFlare = dr_window(8.6, 10.6, 12.35, 13.05, t);
        float flareStroke = sin(dr_ease(10.6, 12.65, t) * PI);
        vec2 flareTarget = vec2(-0.15 + 0.56 * flareStroke, -0.19 + 0.54 * flareStroke);
        flap = mix(flap, flareTarget, wFlare * 0.75);
        sweep += vec2(0.14 * wFlare);

        // Sequential perch fold with 0.10s L/R organic stagger
        float wFoldL = dr_window(12.56, 13.38, 14.20, 14.76, t);
        float wFoldR = dr_window(12.66, 13.48, 14.24, 14.80, t);
        vec2 wFoldLR = vec2(wFoldL, wFoldR);

        float balBounce = 0.16 * sin(dr_ease(12.15, 13.10, t) * PI);
        vec2 perchRest = vec2(-0.34 + balBounce, -0.36 + balBounce * 0.92);
        flap = mix(flap, perchRest, wFoldLR);
        vel *= (1.0 - wFoldLR);

        sweep = mix(sweep, vec2(1.08, 1.05), wFoldLR);
        fold  = vec2(
            dr_window(12.78, 13.60, 14.12, 14.66, t),
            dr_window(12.88, 13.70, 14.16, 14.70, t)
        );

        // Reference: ascending-takeoff.mp4 — wings raise HIGH overhead BEFORE toes leave perch!
        float wPrep  = dr_window(14.18, 14.68, 14.84, 15.18, t);
        float wPower = dr_window(14.84, 15.18, 15.32, 15.85, t);
        float wClimb = dr_window(15.25, 15.85, 17.20, 18.60, t);
        flap = mix(flap, vec2(0.72, 0.70), wPrep * 0.92);
        flap = mix(flap, vec2(-0.95, -0.93), wPower * 0.92);
        flap = mix(flap, cycAng * 0.88, wClimb * 0.55);
        vel += vec2(2.4 * wPrep - 4.0 * wPower);
    }

    shFlap  = clamp(flap, vec2(-1.05), vec2(0.75));
    shVel   = vel;
    shSweep = sweep;
    wFold   = fold;
}

// Rotate a 3D bone vector around Z (flap), Y (sweep), X (pitch/camber)
vec3 dr_rotWingVec(vec3 v, float flapXY, float sweepXZ, float pitchYZ) {
    v.yz = rot2(pitchYZ) * v.yz;
    v.xz = rot2(-sweepXZ) * v.xz;
    v.xy = rot2(flapXY) * v.xy;
    return v;
}

// Build all 11 live 3D wing skeleton joints directly from 120Hz baked physics channels!
void dr_buildWingFromPhysics(
    float shFlap, float shSweep,
    float elFlap, float elSweep,
    float wrFlap, float tipWhip, float fanOpen,
    out vec3 outSh, out vec3 outEl, out vec3 outWr, out vec3 outFl,
    out vec3 f1m, out vec3 f1t, out vec3 f2m, out vec3 f2t,
    out vec3 f3m, out vec3 f3t, out vec3 f4m, out vec3 f4t,
    out vec3 bMin, out vec3 bMax
) {
    outSh = DW_SHOULDER;
    outFl = DW_FLANK;

    // 1. Bone 1 (Humerus: Shoulder -> Elbow) with real 3D figure-8 forward/back sweep!
    vec3 vHum = DW_ELBOW - DW_SHOULDER;
    outEl = outSh + dr_rotWingVec(vHum, shFlap, shSweep, -clamp(shSweep, 0.0, 0.5) * 0.20);

    // 2. Bone 2 (Forearm: Elbow -> Wrist) driven by 2nd-order spring-damper ODE!
    vec3 vFa = DW_WRIST - DW_ELBOW;
    outWr = outEl + dr_rotWingVec(vFa, elFlap, elSweep, -clamp(elSweep - shSweep, 0.0, 0.8) * 0.22);

    // 3. Bones 3..6 (4 Articulated Umbrella-Folding Wing Fingers + 2nd-order Tip Whip!)
    float fCol = 1.0 - clamp(fanOpen, 0.20, 1.0);
    float wrSweep = elSweep + fCol * 0.55;

    vec3 r1m = DW_F1_MID - DW_WRIST, r1t = DW_F1_TIP - DW_F1_MID;
    vec3 r2m = DW_F2_MID - DW_WRIST, r2t = DW_F2_TIP - DW_F2_MID;
    vec3 r3m = DW_F3_MID - DW_WRIST, r3t = DW_F3_TIP - DW_F3_MID;
    vec3 r4m = DW_F4_MID - DW_WRIST, r4t = DW_F4_TIP - DW_F4_MID;

    r2m = mix(r2m, r1m * 0.94 + vec3(0.0, -0.14, -0.06), fCol * 0.82);
    r2t = mix(r2t, r1t * 0.90 + vec3(0.0, -0.12, -0.04), fCol * 0.82);
    r3m = mix(r3m, r1m * 0.78 + vec3(0.0, -0.26, -0.12), fCol * 0.86);
    r3t = mix(r3t, r1t * 0.74 + vec3(0.0, -0.22, -0.08), fCol * 0.86);
    r4m = mix(r4m, r1m * 0.56 + vec3(0.0, -0.34, -0.18), fCol * 0.88);
    r4t = mix(r4t, r1t * 0.52 + vec3(0.0, -0.26, -0.10), fCol * 0.88);

    f1m = outWr + dr_rotWingVec(r1m, wrFlap, wrSweep, 0.0);
    f1t = f1m   + dr_rotWingVec(r1t, wrFlap + tipWhip, wrSweep + fCol * 0.25, -0.12);

    f2m = outWr + dr_rotWingVec(r2m, wrFlap - 0.04, wrSweep + 0.05, 0.0);
    f2t = f2m   + dr_rotWingVec(r2t, wrFlap + tipWhip * 1.10, wrSweep + fCol * 0.28, -0.14);

    f3m = outWr + dr_rotWingVec(r3m, wrFlap - 0.08, wrSweep + 0.10, 0.0);
    f3t = f3m   + dr_rotWingVec(r3t, wrFlap + tipWhip * 1.15, wrSweep + fCol * 0.30, -0.12);

    f4m = outWr + dr_rotWingVec(r4m, wrFlap - 0.10, wrSweep + 0.14, 0.0);
    f4t = f4m   + dr_rotWingVec(r4t, wrFlap + tipWhip * 1.02, wrSweep + fCol * 0.28, -0.10);

    outEl.x = max(outEl.x, 0.18);
    outWr.x = max(outWr.x, 0.20);
    f1m.x = max(f1m.x, 0.16); f1t.x = max(f1t.x, 0.14);
    f2m.x = max(f2m.x, 0.16); f2t.x = max(f2t.x, 0.14);
    f3m.x = max(f3m.x, 0.16); f3t.x = max(f3t.x, 0.14);
    f4m.x = max(f4m.x, 0.16); f4t.x = max(f4t.x, 0.14);

    bMin = min(min(min(outSh, outEl), min(outWr, outFl)),
               min(min(f1t, f2t), min(f3t, f4t)));
    bMin = min(bMin, min(min(f1m, f2m), min(f3m, f4m))) - vec3(0.18);
    bMax = max(max(max(outSh, outEl), max(outWr, outFl)),
               max(max(f1t, f2t), max(f3t, f4t)));
    bMax = max(bMax, max(max(f1m, f2m), max(f3m, f4m))) + vec3(0.18);
}

// Compute all 11 live 3D wing skeleton joints for one side (L or R)!
void dr_buildWingSide(
    float shFlap, float shVel, float shSweep,
    float elFlap, float elFold,
    float wrFlap, float wrFold,
    float tpFlap,
    out vec3 outSh, out vec3 outEl, out vec3 outWr, out vec3 outFl,
    out vec3 f1m, out vec3 f1t, out vec3 f2m, out vec3 f2t,
    out vec3 f3m, out vec3 f3t, out vec3 f4m, out vec3 f4t,
    out vec3 bMin, out vec3 bMax
) {
    // Reference: bat-wing-reorientation.mp4 — pronounced elbow bend & finger feathering on upstroke!
    float upRecov = clamp(shVel * 0.30, 0.0, 0.68);
    float dnLoad  = clamp(-shVel * 0.18, 0.0, 0.42);

    // 1. Shoulder & Flank anchors
    outSh = DW_SHOULDER;
    outFl = DW_FLANK;

    // 2. Bone 1 (Humerus: Shoulder -> Elbow)
    vec3 vHum = DW_ELBOW - DW_SHOULDER;
    outEl = outSh + dr_rotWingVec(vHum, shFlap, shSweep + upRecov * 0.22, -upRecov * 0.18);

    // 3. Bone 2 (Forearm: Elbow -> Wrist) — REAL elbow hinge!
    // Lags behind shoulder flap (elFlap), bends sharply inward on recovery & folds tight on perch!
    vec3 vFa = DW_WRIST - DW_ELBOW;
    float elBendSweep = shSweep + upRecov * 0.68 + elFold * 0.88;
    float elBendFlap  = mix(shFlap, elFlap, 0.85) - elFold * 0.42 - upRecov * 0.28;
    outWr = outEl + dr_rotWingVec(vFa, elBendFlap, elBendSweep, -upRecov * 0.24 - elFold * 0.15);

    // 4. Bones 3..6 (4 Articulated Wing Fingers: Wrist -> Mid -> Tip) — TRUE UMBRELLA FANNING & FOLDING!
    // fanScale: 1.08 on power downstroke -> 0.62 on upstroke recovery -> 0.26 folded tight on perch!
    float fanOpen = clamp(1.0 + dnLoad * 0.18 - upRecov * 0.42 - wrFold * 0.74, 0.24, 1.12);
    float wrSweep = elBendSweep + upRecov * 0.45 + wrFold * 0.72;
    float wrFlapA = mix(elBendFlap, wrFlap, 0.90) - wrFold * 0.34;
    // Tip whip lag: continues on old arc for 3-5 frames when shoulder reverses!
    float tipWhip = clamp((tpFlap - wrFlap) * 1.15, -0.58, 0.58) + dnLoad * 0.22;

    // Rest finger vectors relative to DW_WRIST
    vec3 r1m = DW_F1_MID - DW_WRIST, r1t = DW_F1_TIP - DW_F1_MID;
    vec3 r2m = DW_F2_MID - DW_WRIST, r2t = DW_F2_TIP - DW_F2_MID;
    vec3 r3m = DW_F3_MID - DW_WRIST, r3t = DW_F3_TIP - DW_F3_MID;
    vec3 r4m = DW_F4_MID - DW_WRIST, r4t = DW_F4_TIP - DW_F4_MID;

    // Collapse fan by pulling F2..F4 angularly toward F1 when fanOpen < 1.0 (real umbrella fold!)
    float fCol = 1.0 - clamp(fanOpen, 0.24, 1.0);
    r2m = mix(r2m, r1m * 0.94 + vec3(0.0, -0.14, -0.06), fCol * 0.78);
    r2t = mix(r2t, r1t * 0.90 + vec3(0.0, -0.12, -0.04), fCol * 0.78);
    r3m = mix(r3m, r1m * 0.78 + vec3(0.0, -0.26, -0.12), fCol * 0.82);
    r3t = mix(r3t, r1t * 0.74 + vec3(0.0, -0.22, -0.08), fCol * 0.82);
    r4m = mix(r4m, r1m * 0.56 + vec3(0.0, -0.34, -0.18), fCol * 0.85);
    r4t = mix(r4t, r1t * 0.52 + vec3(0.0, -0.26, -0.10), fCol * 0.85);

    // Rotate proximal phalanx (Wrist -> Mid) & distal phalanx (Mid -> Tip with whip lag!)
    f1m = outWr + dr_rotWingVec(r1m, wrFlapA, wrSweep, 0.0);
    f1t = f1m   + dr_rotWingVec(r1t, wrFlapA + tipWhip, wrSweep + fCol * 0.25, -dnLoad * 0.15);

    f2m = outWr + dr_rotWingVec(r2m, wrFlapA - 0.04, wrSweep + 0.05, 0.0);
    f2t = f2m   + dr_rotWingVec(r2t, wrFlapA + tipWhip * 1.08, wrSweep + fCol * 0.28, -dnLoad * 0.18);

    f3m = outWr + dr_rotWingVec(r3m, wrFlapA - 0.08, wrSweep + 0.10, 0.0);
    f3t = f3m   + dr_rotWingVec(r3t, wrFlapA + tipWhip * 1.12, wrSweep + fCol * 0.30, -dnLoad * 0.16);

    f4m = outWr + dr_rotWingVec(r4m, wrFlapA - 0.10, wrSweep + 0.14, 0.0);
    f4t = f4m   + dr_rotWingVec(r4t, wrFlapA + tipWhip * 1.00, wrSweep + fCol * 0.28, -dnLoad * 0.12);

    // Keep all folded points cleanly on x >= 0.06 so left/right wings never cross torso midline!
    outEl.x = max(outEl.x, 0.18);
    outWr.x = max(outWr.x, 0.20);
    f1m.x = max(f1m.x, 0.16); f1t.x = max(f1t.x, 0.14);
    f2m.x = max(f2m.x, 0.16); f2t.x = max(f2t.x, 0.14);
    f3m.x = max(f3m.x, 0.16); f3t.x = max(f3t.x, 0.14);
    f4m.x = max(f4m.x, 0.16); f4t.x = max(f4t.x, 0.14);

    // Exact tight AABB around this live posed wing for fast raymarch early-out!
    bMin = min(min(min(outSh, outEl), min(outWr, outFl)),
               min(min(f1t, f2t), min(f3t, f4t)));
    bMin = min(bMin, min(min(f1m, f2m), min(f3m, f4m))) - vec3(0.18);
    bMax = max(max(max(outSh, outEl), max(outWr, outFl)),
               max(max(f1t, f2t), max(f3t, f4t)));
    bMax = max(bMax, max(max(f1m, f2m), max(f3m, f4m))) + vec3(0.18);
}

// ============================================================================
// TRUE 4-BONE FORELEG & HINDLEG FK/IK SOLVERS (ZERO STICK-LEGS!)
// ============================================================================
void dr_buildForeleg(
    float t, bool isLand, float tTouch, float tLift, float sidePhase, float bankRoll, float chestHeave,
    vec3 localPinFoot,
    out vec3 P_sh, out vec3 P_el, out vec3 P_wr, out float handAng, out float curl
) {
    // Rest bone lengths from part3_limbs.glsl:
    // P_sh=(0.21,-0.04,0.30), P_el=(0.29,-0.44,0.08) -> L1 = 0.4635
    // P_wr=(0.27,-0.86,0.38)                         -> L2 = 0.5165
    const float L1 = 0.4635;
    const float L2 = 0.5165;
    P_sh = vec3(0.21, -0.04, 0.30);

    // --- A. LIVING AIRBORNE FK POSE (Coupled wingbeat recoil + lagged forearm/wrist + bank trim!) ---
    float wDeploy = isLand ? dr_window(tTouch - 2.15, tTouch - 0.30, tLift + 0.50, tLift + 1.45, t) : 0.0;
    float wReach  = isLand ? dr_window(tTouch - 1.45, tTouch - 0.22, tTouch - 0.02, tTouch + 0.20, t) : 0.0;
    float wPeel   = isLand ? dr_window(tLift - 0.06, tLift + 0.14, tLift + 0.26, tLift + 0.62, t) : 0.0;

    // Coupled flight cycle: chest heave + phase-lagged elbow/wrist/claw articulation (NEVER frozen!)
    float beatPh = t * (TAU * 0.55) + sidePhase;
    float bankTrim = bankRoll * ((sidePhase > 0.0) ? -0.35 : 0.35);
    float flyHum  = -1.04 + 0.28 * sin(beatPh - 0.4) - 0.85 * chestHeave + bankTrim;
    float flyFa   =  0.64 + 0.38 * sin(beatPh - 1.1) + 0.55 * chestHeave - bankTrim * 0.6;
    float flyHand = -0.76 + 0.44 * sin(beatPh - 1.8);
    float flyCurl =  0.78 + 0.28 * sin(beatPh - 2.2);

    float humAng = mix(flyHum, 0.44 * wReach - 0.32 * wPeel, wDeploy);
    float faAng  = mix(flyFa,  0.28 * wReach - 0.48 * wPeel, wDeploy);

    // Subtle lateral breathing/bank splay on elbow X
    float elX = 0.08 + 0.03 * sin(beatPh - 0.8) * (1.0 - wDeploy);
    vec3 elFK = P_sh + vec3(elX, -L1 * cos(humAng), L1 * sin(humAng));
    vec3 wrFK = elFK + vec3(-0.02, -L2 * cos(faAng),  L2 * sin(faAng));
    float handFK = mix(flyHand, 0.36 * wReach - 0.62 * wPeel, wDeploy);
    float curlFK = mix(flyCurl, -0.25 * wReach - 0.15 * wPeel, wDeploy);

    // Reference: feline-joint-curves.jpg — distal wrist cushions FIRST on impact, then elbow collapses deeply!
    float wPlant = isLand ? dr_window(tTouch - 0.08, tTouch + 0.14, tLift - 0.08, tLift + 0.08, t) : 0.0;
    float wImpactWr = isLand ? sin(dr_ease(tTouch, tTouch + 0.42, t) * PI) : 0.0;
    if (wPlant > 0.001) {
        // Wrist dips early on impact (distal-to-proximal cushion) while toes stay locked flat!
        vec3 wrTarget = localPinFoot + vec3(0.0, 0.36 - 0.05 * wImpactWr, -0.09 + 0.04 * wImpactWr);
        wrTarget.x = clamp(wrTarget.x, 0.18, 0.42);
        vec3 elIK = dr_solve2BoneIK(P_sh, wrTarget, L1, L2, -1.0, 0.32);
        P_el    = mix(elFK, elIK, wPlant);
        P_wr    = mix(wrFK, wrTarget, wPlant);
        handAng = mix(handFK, 0.06 + 0.28 * wImpactWr, wPlant);
        curl    = mix(curlFK, -0.22, wPlant); // Wide splayed gripping talons (landing-foot-contact.mp4)!
    } else {
        P_el    = elFK;
        P_wr    = wrFK;
        handAng = handFK;
        curl    = curlFK;
    }
}

void dr_buildHindleg(
    float t, bool isLand, float tTouch, float tLift, float sidePhase, float bankRoll, float chestHeave,
    vec3 localPinFoot,
    out vec3 P_hip, out vec3 P_kn, out vec3 P_hk, out vec3 P_pw, out float footAng, out float curl
) {
    // Rest bone lengths from part3_limbs.glsl:
    // P_hip=(0.22,-0.08,-0.66), P_kn=(0.36,-0.48,-0.44) -> L1 = 0.477
    // P_hk =(0.33,-0.84,-0.78)                          -> L2 = 0.496
    // P_pw =(0.32,-1.18,-0.54)                          -> L3 = 0.416
    const float L1 = 0.477;
    const float L2 = 0.496;
    const float L3 = 0.416;
    P_hip = vec3(0.22, -0.08, -0.66);

    // --- A. LIVING AIRBORNE 3-BONE FK POSE (Coupled wingbeat pump + lagged knee/hock/toe whip!) ---
    float wDeploy = isLand ? dr_window(tTouch - 2.35, tTouch - 0.32, tLift + 0.58, tLift + 1.55, t) : 0.0;
    float wReach  = isLand ? dr_window(tTouch - 1.55, tTouch - 0.22, tTouch - 0.02, tTouch + 0.22, t) : 0.0;
    float wPeel   = isLand ? dr_window(tLift - 0.06, tLift + 0.16, tLift + 0.30, tLift + 0.72, t) : 0.0;

    float beatPh = t * (TAU * 0.55) + sidePhase;
    float bankTrim = bankRoll * ((sidePhase > 0.0) ? -0.40 : 0.40);
    // Cascading phase lag down the leg: Hip (-0.7) -> Knee (-1.4) -> Hock (-2.1) -> Toes (-2.7)!
    float flyA1   = -0.58 + 0.30 * sin(beatPh - 0.7) + 0.75 * chestHeave + bankTrim;
    float flyA2   = -1.24 + 0.38 * sin(beatPh - 1.4) - 0.50 * chestHeave;
    float flyA3   = -0.82 + 0.44 * sin(beatPh - 2.1);
    float flyFoot = -0.76 + 0.48 * sin(beatPh - 2.7);
    float flyCurl =  0.74 + 0.30 * sin(beatPh - 3.0);

    float a1 = mix(flyA1,  0.74 * wReach - 0.52 * wPeel, wDeploy);
    float a2 = mix(flyA2, -0.38 * wReach - 0.45 * wPeel, wDeploy);
    float a3 = mix(flyA3,  0.52 * wReach - 0.35 * wPeel, wDeploy);

    float knX = 0.14 + 0.03 * sin(beatPh - 1.0) * (1.0 - wDeploy);
    vec3 knFK = P_hip + vec3( knX,  -L1 * cos(a1), L1 * sin(a1));
    vec3 hkFK = knFK  + vec3(-0.03, -L2 * cos(a2), L2 * sin(a2));
    vec3 pwFK = hkFK  + vec3(-0.01, -L3 * cos(a3), L3 * sin(a3));
    float ftFK   = mix(flyFoot,  0.42 * wReach - 0.68 * wPeel, wDeploy);
    float curlFK = mix(flyCurl, -0.28 * wReach - 0.20 * wPeel, wDeploy);

    // Reference: feline-joint-curves.jpg — ankle/hock flexes FIRST on impact, then knee collapses deeply!
    float wPlant = isLand ? dr_window(tTouch - 0.08, tTouch + 0.14, tLift - 0.08, tLift + 0.08, t) : 0.0;
    float wImpactAnk = isLand ? sin(dr_ease(tTouch, tTouch + 0.45, t) * PI) : 0.0;
    if (wPlant > 0.001) {
        vec3 pwTarget = localPinFoot + vec3(0.0, 0.30, -0.05);
        pwTarget.x = clamp(pwTarget.x, 0.22, 0.46);

        float vertSpan = max(P_hip.y - pwTarget.y, 0.38);
        float compAmt  = clamp((1.12 - vertSpan) / 0.46, 0.0, 1.0);

        // Hock drops rapidly on initial impact (wImpactAnk) AND deeply during sit-back coil (compAmt)!
        float metaAng = mix(0.56, 1.15, clamp(compAmt + 0.35 * wImpactAnk, 0.0, 1.0));
        vec3 hkIK = pwTarget + vec3(0.01, L3 * cos(metaAng), -L3 * sin(metaAng));
        vec3 knIK = dr_solve2BoneIK(P_hip, hkIK, L1, L2, 1.0, 0.39);

        P_kn    = mix(knFK, knIK, wPlant);
        P_hk    = mix(hkFK, hkIK, wPlant);
        P_pw    = mix(pwFK, pwTarget, wPlant);
        footAng = mix(ftFK, 0.05 + 0.22 * wImpactAnk, wPlant);
        curl    = mix(curlFK, -0.24, wPlant);
    } else {
        P_kn    = knFK;
        P_hk    = hkFK;
        P_pw    = pwFK;
        footAng = ftFK;
        curl    = curlFK;
    }
}

// ============================================================================
// MASTER FRAME POSE UPDATE (COMPUTES ALL 35 LIVE BONES ONCE PER FRAME!)
// ============================================================================
void dr_updatePose(float tRaw, bool forceLanding) {
    float cycleNum = floor(tRaw / DR_LOOP_SEC);
    float t = mod(tRaw, DR_LOOP_SEC);
    bool isLand = forceLanding || (mod(cycleNum, 2.0) < 0.5);

    vec3 pNow, vel;
    float latAcc, bankRoll;
    dr_evalKinematics(t, cycleNum, forceLanding, pNow, vel, latAcc, bankRoll);

    // Lead (t+0.28s) & lagged (t-0.18, -0.36, -0.58s) kinematics for organic spine & tail wave
    vec3 pLead, vLead, pLag1, vLag1, pLag2, vLag2, pLag3, vLag3;
    float latLead, bankLead, latLag1, bankLag1, latLag2, bankLag2, latLag3, bankLag3;
    dr_evalKinematics(t + 0.28, cycleNum, forceLanding, pLead, vLead, latLead, bankLead);
    dr_evalKinematics(t - 0.18, cycleNum, forceLanding, pLag1, vLag1, latLag1, bankLag1);
    dr_evalKinematics(t - 0.36, cycleNum, forceLanding, pLag2, vLag2, latLag2, bankLag2);
    dr_evalKinematics(t - 0.58, cycleNum, forceLanding, pLag3, vLag3, latLag3, bankLag3);

    float wPerch  = isLand ? dr_window(12.05, 12.55, 14.62, 15.05, t) : 0.0;
    float wFlare  = isLand ? dr_window(8.50, 10.60, 12.15, 12.75, t) : 0.0;
    float wLaunch = isLand ? dr_window(14.55, 15.40, 17.20, 18.60, t) : 0.0;

    // Horizontal-separated flight forward vector (guarantees athletic climb pitch on takeoff!)
    float bridgeSlope = -4.2 * (TAU / LOOP_LEN) * cos(DR_Z_PERCH * (TAU / LOOP_LEN));
    vec3 perchFwd = normalize(vec3(bridgeSlope, 0.0, 1.0));
    vec2 velXZ = vec2(vel.x, vel.z);
    float hSpeed = length(velXZ);
    vec3 horizDir = (hSpeed > 0.10) ? normalize(vec3(vel.x, 0.0, vel.z)) : perchFwd;
    horizDir = normalize(mix(perchFwd, horizDir, smoothstep(0.25, 1.65, hSpeed)));
    float climbSlope = clamp(vel.y / max(hSpeed, 2.4), -0.34, 0.34);
    vec3 flightFwd = normalize(horizDir + vec3(0.0, climbSlope, 0.0));

    vec3 fwd = normalize(mix(flightFwd, perchFwd, wPerch));
    float compPitch   = isLand ? (-0.12 * sin(dr_ease(12.18, 13.15, t) * PI)) : 0.0;
    float crouchPitch = isLand ? (-0.15 * sin(dr_ease(14.10, 14.66, t) * PI)) : 0.0;
    float flarePitch  = 0.46 * wFlare + compPitch + crouchPitch + 0.05 * wLaunch;
    if (abs(flarePitch) > 0.001) {
        vec3 sideTmp = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
        vec3 upTmp   = cross(fwd, sideTmp);
        fwd = normalize(fwd * cos(flarePitch) + upTmp * sin(flarePitch));
    }

    vec3 worldRight0 = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
    vec3 worldUp0    = cross(fwd, worldRight0);
    vec3 worldRight  = worldRight0 * cos(bankRoll) + worldUp0 * sin(bankRoll);
    vec3 worldUp     = cross(fwd, worldRight);

    // --- 0. SAMPLE 120Hz BAKED COUPLED PHYSICS SPLINES (C1-periodic Catmull-Rom!) ---
    vec4 bW0, bW1, bW2, bBody, bSp0, bSp1;
    dr_sampleBakedMotion(t, bW0, bW1, bW2, bBody, bSp0, bSp1);

    // Apply Newton's-3rd-law aerodynamic chest heave directly to root height on landing pass!
    if (isLand) {
        pNow.y += bBody.z * (1.0 - wPerch);
    }

    gDrRootPos     = pNow;
    gDrWorldToLcl  = transpose(mat3(worldRight, worldUp, fwd));
    gDrPerchWeight = wPerch;
    gDrBreath      = 0.018 * sin(t * 2.6) * wPerch;

    // --- 1. LIVE 7-BONE SPINE, NECK & WHIP TAIL (Driven by 120Hz coupled spring-damper ODEs!) ---
    float beatPh = t * (TAU * 0.55);
    float wAir   = 1.0 - wPerch;
    float gazeLaunch = isLand ? dr_window(13.80, 14.25, 14.85, 15.40, t) : 0.0;
    float gazeLand   = isLand ? dr_window(9.00, 10.60, 12.15, 12.75, t) : 0.0;
    float wCrouch    = isLand ? (dr_ease(13.85, 14.42, t) * (1.0 - dr_ease(14.52, 14.74, t))) : 0.0;
    float wComp      = isLand ? sin(dr_ease(12.10, 13.25, t) * PI) : 0.0;

    float neckYaw = isLand ? bSp0.x : (clamp(latLead * 0.14, -0.32, 0.32) * wAir);
    float neckExt = 0.24 * wAir + 0.32 * wLaunch - 0.12 * wFlare - 0.10 * wCrouch;
    float neckBob = isLand ? bSp0.y : (0.06 * sin(beatPh - 0.4) * wAir);

    gSpC0 = vec3(0.0, 0.52 - 0.06 * wCrouch, 0.36 + 0.04 * neckExt);
    gSpB0 = vec3(neckYaw * 0.24, 0.86 + neckBob * 0.55 - 0.10 * neckExt, 0.30 + 0.26 * neckExt);
    gSpA0 = vec3(neckYaw * 0.56, 1.18 + neckBob - 0.16 * neckExt, 0.66 + 0.34 * neckExt);
    gDrHeadPosLive = gSpA0 + vec3(0.0, 0.02, 0.04);
    gDrHeadYaw     = neckYaw * 0.72 + clamp((latLead - latAcc) * 0.14, -0.22, 0.22) * wAir - 0.14 * gazeLaunch * wPerch;
    gDrHeadPitch   = -0.14 * gazeLand + 0.18 * gazeLaunch - 0.12 * neckExt + 0.05 * sin(t * 2.1) * wPerch;

    float spineFlex = (isLand ? (-0.25 * bBody.z * wAir) : (0.07 * sin(beatPh + 0.5) * wAir))
                    + 0.14 * wCrouch + 0.10 * wComp - 0.10 * wFlare;
    gSpC1 = vec3(clamp(-latLag1 * 0.04, -0.10, 0.10) * wAir, -0.02 + spineFlex, -0.14);
    gSpC2 = vec3(clamp(-latLag1 * 0.10, -0.22, 0.22) * wAir, -0.13 + spineFlex * 0.6 - 0.14 * wFlare, -0.92);
    gDrPelvisRoll = isLand ? clamp(bBody.w, -0.45, 0.45) : (clamp((bankLag1 - bankRoll) * 0.85, -0.40, 0.40) * wAir);

    // TRUE 20-BONE ARTICULATED WHIP TAIL (gTailP[0..20], exact C1 smooth curvature, ZERO kinks!)
    // Integrates 20 rigid-length vertebrae (0.142m each = 2.84m total) starting strictly tangent
    // to the pelvis (gSpC2 -> B2), with a smooth traveling 3D S-wave + bank whip + perch deck lift!
    float tailDeckLift = isLand ? dr_window(9.2, 11.4, 15.5, 17.2, t) : 0.0;
    float t1x = isLand ? bSp0.z : (clamp(-latLag2 * 0.28, -0.58, 0.58) * wAir);
    float t1y = isLand ? bSp0.w : (0.18 * sin(beatPh - 1.3) * wAir);
    float t2x = isLand ? bSp1.x : (clamp(-latLag3 * 0.48, -0.92, 0.92) * wAir);
    float t2y = isLand ? bSp1.y : (0.28 * sin(beatPh - 2.3) * wAir);

    vec3 b1Tmp = gSpC0 + 1.15 * (gSpC0 - gSpB0);
    vec3 b2Tmp = gSpC1 + 0.56 * (gSpC1 - b1Tmp);
    vec3 tDir  = normalize(gSpC2 - b2Tmp); // Exact C1 exit tangent from pelvis!
    vec3 tPos  = gSpC2;
    gTailP[0]  = tPos;
    gTailBMin  = tPos;
    gTailBMax  = tPos;

    for (int ti = 0; ti < 20; ti++) {
        float u = (float(ti) + 0.5) / 20.0;
        // Progressive flexibility: base is muscular & stiff, tip is supple & whippy!
        float flex = 0.28 + 0.72 * u;

        // Smooth traveling 3D sinusoidal wave + 120Hz physics inertia (max ~6 deg/vertebra -> ZERO kinks!)
        float waveYaw   = 0.042 * sin(beatPh * 0.5 - u * 4.6) * flex * wAir
                        + 0.055 * mix(t1x, t2x, u) * (0.45 + 0.55 * (1.0 - u));
        float wavePitch = 0.048 * sin(beatPh - u * 4.2) * flex * wAir
                        + 0.045 * mix(t1y, t2y, u) * (0.45 + 0.55 * (1.0 - u));

        // Gentle graceful perch/landing arch lifting the 20-bone tail cleanly above the marble deck!
        float perchArch = tailDeckLift * (0.052 * (1.0 - u * 0.65) - 0.036 * smoothstep(0.55, 1.0, u));
        float dYaw   = clamp(waveYaw, -0.11, 0.11);
        float dPitch = clamp(wavePitch + perchArch, -0.10, 0.11);

        tDir.xz = rot2(dYaw) * tDir.xz;
        tDir.yz = rot2(dPitch) * tDir.yz;
        tDir = normalize(tDir);

        tPos += tDir * 0.142;
        gTailP[ti + 1] = tPos;
        gTailBMin = min(gTailBMin, tPos);
        gTailBMax = max(gTailBMax, tPos);
    }
    gTailBMin -= vec3(0.24);
    gTailBMax += vec3(0.24);

    // --- 2. LIVE 6-BONE FK WINGS L & R (120Hz Physics Figure-8 + 2nd-Order Whip!) ---
    if (isLand) {
        dr_buildWingFromPhysics(
            bW0.x, bW0.z, bW1.x, bW1.z, bW2.x, bW2.z, bBody.x,
            gWL_sh, gWL_el, gWL_wr, gWL_fl,
            gWL_f1m, gWL_f1t, gWL_f2m, gWL_f2t, gWL_f3m, gWL_f3t, gWL_f4m, gWL_f4t,
            gWL_bMin, gWL_bMax
        );
        dr_buildWingFromPhysics(
            bW0.y, bW0.w, bW1.y, bW1.w, bW2.y, bW2.w, bBody.y,
            gWR_sh, gWR_el, gWR_wr, gWR_fl,
            gWR_f1m, gWR_f1t, gWR_f2m, gWR_f2t, gWR_f3m, gWR_f3t, gWR_f4m, gWR_f4t,
            gWR_bMin, gWR_bMax
        );
    } else {
        vec2 shFlap, shVel, shSweep, shFold;
        vec2 elFlap, elVel, elSweep, elFold;
        vec2 wrFlap, wrVel, wrSweep, wrFold;
        vec2 tpFlap, tpVel, tpSweep, tpFold;
        dr_evalWingDrivers(t,         cycleNum, forceLanding, shFlap, shVel, shSweep, shFold);
        dr_evalWingDrivers(t - 0.080, cycleNum, forceLanding, elFlap, elVel, elSweep, elFold);
        dr_evalWingDrivers(t - 0.160, cycleNum, forceLanding, wrFlap, wrVel, wrSweep, wrFold);
        dr_evalWingDrivers(t - 0.240, cycleNum, forceLanding, tpFlap, tpVel, tpSweep, tpFold);
        dr_buildWingSide(
            shFlap.x, shVel.x, shSweep.x, elFlap.x, elFold.x, wrFlap.x, wrFold.x, tpFlap.x,
            gWL_sh, gWL_el, gWL_wr, gWL_fl,
            gWL_f1m, gWL_f1t, gWL_f2m, gWL_f2t, gWL_f3m, gWL_f3t, gWL_f4m, gWL_f4t,
            gWL_bMin, gWL_bMax
        );
        dr_buildWingSide(
            shFlap.y, shVel.y, shSweep.y, elFlap.y, elFold.y, wrFlap.y, wrFold.y, tpFlap.y,
            gWR_sh, gWR_el, gWR_wr, gWR_fl,
            gWR_f1m, gWR_f1t, gWR_f2m, gWR_f2t, gWR_f3m, gWR_f3t, gWR_f4m, gWR_f4t,
            gWR_bMin, gWR_bMax
        );
    }

    // --- 3. LIVE 4-BONE FK/IK FORELEGS & HINDLEGS (Exact World Bridge Pinning!) ---
    vec3 perchRight = normalize(cross(vec3(0.0, 1.0, 0.0), perchFwd));
    vec3 perchDeck  = vec3(bridgeCenterX(DR_Z_PERCH), 0.0, DR_Z_PERCH);

    // Fixed world stone targets for all 4 paws on the marble bridge deck (y = 0.00m)
    vec3 wPinFL = perchDeck + (perchRight * (-0.28) + perchFwd * ( 0.47)) * DR_SCALE;
    vec3 wPinFR = perchDeck + (perchRight * ( 0.28) + perchFwd * ( 0.47)) * DR_SCALE;
    vec3 wPinHL = perchDeck + (perchRight * (-0.32) + perchFwd * (-0.54)) * DR_SCALE;
    vec3 wPinHR = perchDeck + (perchRight * ( 0.32) + perchFwd * (-0.54)) * DR_SCALE;

    // Transform into dragon local space (and mirror X for left limbs since limb SDF uses x >= 0!)
    vec3 lPinFL = (gDrWorldToLcl * (wPinFL - gDrRootPos)) / DR_SCALE; lPinFL.x = -lPinFL.x;
    vec3 lPinFR = (gDrWorldToLcl * (wPinFR - gDrRootPos)) / DR_SCALE;
    vec3 lPinHL = (gDrWorldToLcl * (wPinHL - gDrRootPos)) / DR_SCALE; lPinHL.x = -lPinHL.x;
    vec3 lPinHR = (gDrWorldToLcl * (wPinHR - gDrRootPos)) / DR_SCALE;

    // Staggered 4-foot touchdown & toe peel + subtle L/R flight phase offset (0.28 rad) so limbs never mirror-freeze!
    // Touch: HL (12.12s) -> HR (12.26s) -> FL (12.40s) -> FR (12.54s)
    // Peel : FL (14.66s) -> FR (14.72s) -> HL (14.80s) -> HR (14.86s)
    float heaveIn = isLand ? bBody.z : (0.12 * sin(beatPh));
    dr_buildForeleg(t, isLand, 12.40, 14.66, -0.14, bankRoll, heaveIn, lPinFL, gFL_sh, gFL_el, gFL_wr, gFL_handAng, gFL_curl);
    dr_buildForeleg(t, isLand, 12.54, 14.72,  0.14, bankRoll, heaveIn, lPinFR, gFR_sh, gFR_el, gFR_wr, gFR_handAng, gFR_curl);
    dr_buildHindleg(t, isLand, 12.12, 14.80, -0.22, bankRoll, heaveIn, lPinHL, gHL_hip, gHL_kn, gHL_hk, gHL_pw, gHL_footAng, gHL_curl);
    dr_buildHindleg(t, isLand, 12.26, 14.86,  0.22, bankRoll, heaveIn, lPinHR, gHR_hip, gHR_kn, gHR_hk, gHR_pw, gHR_footAng, gHR_curl);

    // Conservative world bounding sphere radius covering streamed whip tail & open wings!
    gDrBoundR = mix(3.45, 2.95, wPerch) * DR_SCALE;
}

// ============================================================================
// LIVE SKELETAL COORDINATE MAPPINGS & PARAMETRIC BONE SDFs
// ============================================================================
vec3 dr_toLocal(vec3 pWorld) {
    return (gDrWorldToLcl * (pWorld - gDrRootPos)) / DR_SCALE;
}

vec3 dr_poseHeadSpace(vec3 q) {
    vec3 ph = q - gDrHeadPosLive;
    ph.xz = rot2(-gDrHeadYaw) * ph.xz;
    ph.yz = rot2(DR_HEAD_PITCH - gDrHeadPitch) * ph.yz;
    return ph;
}

vec3 dr_poseBodySpace(vec3 q) {
    vec3 qb = q;
    // Lagged pelvic roll behind chest (spine/neck/tail articulation is already LIVE in db_sampleSpine!)
    float wPelvis = 1.0 - smoothstep(-0.75, -0.15, qb.z);
    if (wPelvis > 0.001) {
        vec3 pp = qb - vec3(0.0, -0.05, -0.25);
        pp.xy = rot2(-gDrPelvisRoll * wPelvis) * pp.xy;
        qb = pp + vec3(0.0, -0.05, -0.25);
    }
    qb.x /= (1.0 + gDrBreath * exp(-dot(qb - vec3(0.0, 0.02, 0.35), qb - vec3(0.0, 0.02, 0.35)) * 4.0));
    return qb;
}

// --- True 4-Bone Parametric Foreleg SDF (Humerus + Forearm + Wrist + Articulated Fingers!) ---
vec2 dr_sdForelegSkel(vec3 q, vec3 P_sh, vec3 P_el, vec3 P_wr, float handAng, float curl) {
    vec3 bMin = min(min(P_sh, P_el), P_wr) - vec3(0.24, 0.42, 0.34);
    vec3 bMax = max(max(P_sh, P_el), P_wr) + vec3(0.24, 0.22, 0.36);
    float dBox = sdBox(q - 0.5 * (bMin + bMax), 0.5 * (bMax - bMin));
    if (dBox > 0.12) return vec2(dBox, DL_MAT_SKIN);

    // 1. Bone 1: Humerus (Shoulder -> Elbow) + sleek muscle silhouette
    vec2 hum = dl_sdAnatCapsule(q, P_sh, P_el, 0.115, 0.070, 1.18);
    float elbowJoint = length((q - P_el) * vec3(1.12, 1.0, 0.96)) - 0.064;
    float dUpper = dl_smin(hum.x, elbowJoint, 0.022);

    // 2. Bone 2: Forearm (Elbow -> Wrist) + flexor/extensor taper
    vec2 fore = dl_sdAnatCapsule(q, P_el, P_wr, 0.068, 0.045, 1.10);
    float foreBulge = sin(clamp(fore.y * 1.30, 0.0, 1.0) * 3.14159) * 0.011 * (1.0 - fore.y * 0.68);
    float dFore = fore.x - foreBulge;
    float dArm = dl_smin(dUpper, dFore, 0.028);

    // Overlapping 3D diamond scales along live humerus & forearm bones!
    if (dArm < 0.032) {
        float scHum = dl_limbScales(q, P_sh, P_el, 13.0, 30.0, 1.0);
        float scFor = dl_limbScales(q, P_el, P_wr, 12.0, 36.0, 1.0);
        float blend = 1.0 - smoothstep(-0.035, 0.035, dFore - dUpper);
        dArm = (dArm - mix(scHum, scFor, blend) * 0.0040) * 0.84;
    }

    // 3. Swept-back elbow spur anchored to live elbow joint!
    vec3 elBack = normalize(P_el - mix(P_sh, P_wr, 0.5) + vec3(0.0, 0.0, -0.05));
    float dSpur = dl_sdCurvedTalon(q, P_el + elBack * 0.03, P_el + elBack * 0.08, P_el + elBack * 0.12 + vec3(0.01, 0.02, 0.0), 0.020, 0.0015);
    vec2 res = dl_minMat(vec2(dArm, DL_MAT_SKIN), vec2(dSpur, DL_MAT_TALON));

    // 4. Bone 3 & 4: Articulated Wrist, Palm & 4 Curling/Spreading Taloned Fingers!
    vec3 qh = q - P_wr;
    qh.yz = rot2(-handAng) * qh.yz;
    float dHandBox = sdBox(qh - vec3(0.01, -0.20, 0.08), vec3(0.20, 0.28, 0.24));
    if (dHandBox < res.x + 0.025) {
        vec3 P_palm = vec3(0.004, -0.088, 0.060);
        float dPalm = dl_smin(dl_sdAnatCapsule(qh, vec3(0.0), P_palm, 0.044, 0.041, 1.05).x,
                              length((qh - P_palm) * vec3(0.76, 1.18, 1.06)) - 0.044, 0.015);
        res = dl_sminMat(res, vec2(dPalm, DL_MAT_SKIN), 0.015);

        // Apply live finger curl to distal phalanges & talons around knuckle line!
        vec3 qf = qh - P_palm;
        float wCurl = smoothstep(0.02, 0.14, length(qf));
        qf.yz = rot2(-curl * 0.65 * wCurl) * qf.yz;
        qf += P_palm;

        vec2 f1 = dl_sdArticulatedDigit(qf, vec3(-0.038, -0.104, 0.086), vec3(-0.072, -0.178, 0.134), vec3(-0.084, -0.250, 0.138),
                                        0.021, 0.0165, 0.0125, vec3(-0.090, -0.308, 0.132), vec3(-0.082, -0.354, 0.080), 0.0155);
        vec2 f2 = dl_sdArticulatedDigit(qf, vec3( 0.006, -0.106, 0.100), vec3( 0.010, -0.192, 0.164), vec3( 0.012, -0.276, 0.170),
                                        0.023, 0.018,  0.0135, vec3( 0.013, -0.348, 0.162), vec3( 0.006, -0.400, 0.100), 0.0175);
        vec2 f3 = dl_sdArticulatedDigit(qf, vec3( 0.048, -0.102, 0.082), vec3( 0.084, -0.174, 0.126), vec3( 0.096, -0.242, 0.128),
                                        0.0205, 0.016, 0.012,  vec3( 0.102, -0.300, 0.120), vec3( 0.088, -0.342, 0.072), 0.015);
        vec2 f4 = dl_sdDewclaw(qf, vec3(-0.038, -0.054, 0.016), vec3(-0.074, -0.110, -0.008),
                               0.0185, 0.0135, vec3(-0.092, -0.162, -0.016), vec3(-0.072, -0.198, 0.016), 0.0145);

        vec2 fingers = dl_minMat(dl_minMat(f1, f2), dl_minMat(f3, f4));
        if (fingers.y == DL_MAT_SKIN && res.y == DL_MAT_SKIN) res.x = dl_smin(res.x, fingers.x, 0.011);
        else res = dl_minMat(res, fingers);
    }
    return res;
}

// --- True 4-Bone Parametric Hindleg SDF (Thigh + Shin + Metatarsal + Articulated Foot/Toes!) ---
vec2 dr_sdHindlegSkel(vec3 q, vec3 P_hip, vec3 P_kn, vec3 P_hk, vec3 P_pw, float footAng, float curl) {
    vec3 bMin = min(min(P_hip, P_kn), min(P_hk, P_pw)) - vec3(0.24, 0.44, 0.36);
    vec3 bMax = max(max(P_hip, P_kn), max(P_hk, P_pw)) + vec3(0.24, 0.22, 0.36);
    float dBox = sdBox(q - 0.5 * (bMin + bMax), 0.5 * (bMax - bMin));
    if (dBox > 0.12) return vec2(dBox, DL_MAT_SKIN);

    // 1. Bone 1: Muscular Feline Thigh (Hip -> Knee)
    vec2 thigh = dl_sdAnatCapsule(q, P_hip, P_kn, 0.145, 0.092, 1.24);
    float kneeCap = length((q - P_kn) * vec3(1.18, 1.0, 0.96)) - 0.072;
    float dThigh = dl_smin(thigh.x, kneeCap, 0.024);

    // 2. Bone 2: Athletic Shin (Knee -> Hock) + Achilles tendon cord
    vec2 shin = dl_sdAnatCapsule(q, P_kn, P_hk, 0.082, 0.052, 1.15);
    float hockJoint = length((q - P_hk) * vec3(1.15, 1.0, 0.95)) - 0.050;
    float dShin = dl_smin(shin.x, hockJoint, 0.018);

    // 3. Bone 3: Sinewy Metatarsal Ankle (Hock -> Paw)
    vec2 meta = dl_sdAnatCapsule(q, P_hk, P_pw, 0.050, 0.044, 1.10);

    float dLeg = dl_smin(dThigh, dShin, 0.030);
    dLeg = dl_smin(dLeg, meta.x, 0.022);

    // Overlapping 3D osteoderm scales along live thigh, shin & metatarsal!
    if (dLeg < 0.036) {
        float scThigh = dl_limbScales(q, P_hip, P_kn, 12.0, 25.0, 1.0);
        float scShin  = dl_limbScales(q, P_kn,  P_hk, 12.0, 33.0, 1.0);
        float scMeta  = dl_dorsalScutes(q, P_hk, P_pw, 10.0);
        float wShin = 1.0 - smoothstep(-0.035, 0.035, dShin - dThigh);
        float wMeta = 1.0 - smoothstep(-0.028, 0.028, meta.x - min(dThigh, dShin));
        float sc = mix(mix(scThigh, scShin, wShin), scMeta, wMeta);
        dLeg = (dLeg - sc * 0.0044) * 0.82;
    }

    // Hock heel spur anchored to live hock joint
    vec3 hkBack = normalize(P_hk - mix(P_kn, P_pw, 0.5) + vec3(0.0, 0.0, -0.05));
    float dHeelSpur = dl_sdCurvedTalon(q, P_hk + hkBack * 0.03, P_hk + hkBack * 0.08, P_hk + hkBack * 0.11 + vec3(0.0, -0.04, 0.0), 0.019, 0.0015);
    vec2 res = dl_minMat(vec2(dLeg, DL_MAT_SKIN), vec2(dHeelSpur, DL_MAT_TALON));

    // 4. Bone 4: Articulated Foot Pad & 4 Curling/Spreading Taloned Toes!
    vec3 qf0 = q - P_pw;
    qf0.yz = rot2(-footAng) * qf0.yz;
    float dFootBox = sdBox(qf0 - vec3(0.0, -0.19, 0.07), vec3(0.22, 0.30, 0.25));
    if (dFootBox < res.x + 0.025) {
        vec3 P_ft = vec3(0.002, -0.070, 0.054);
        float dFoot = dl_smin(dl_sdAnatCapsule(qf0, vec3(0.0), P_ft, 0.045, 0.044, 1.06).x,
                              length((qf0 - P_ft) * vec3(0.74, 1.16, 1.04)) - 0.045, 0.016);
        res = dl_sminMat(res, vec2(dFoot, DL_MAT_SKIN), 0.015);

        vec3 qt = qf0 - P_ft;
        float wCurl = smoothstep(0.02, 0.15, length(qt));
        qt.yz = rot2(-curl * 0.65 * wCurl) * qt.yz;
        qt += P_ft;

        vec2 t1 = dl_sdArticulatedDigit(qt, vec3(-0.046, -0.082, 0.082), vec3(-0.082, -0.156, 0.138), vec3(-0.094, -0.226, 0.144),
                                        0.0235, 0.0185, 0.014, vec3(-0.102, -0.290, 0.138), vec3(-0.092, -0.340, 0.082), 0.0175);
        vec2 t2 = dl_sdArticulatedDigit(qt, vec3( 0.002, -0.084, 0.100), vec3( 0.005, -0.170, 0.168), vec3( 0.007, -0.254, 0.174),
                                        0.026,  0.0205, 0.015, vec3( 0.009, -0.332, 0.166), vec3( 0.002, -0.388, 0.102), 0.0195);
        vec2 t3 = dl_sdArticulatedDigit(qt, vec3( 0.050, -0.080, 0.078), vec3( 0.090, -0.152, 0.130), vec3( 0.102, -0.220, 0.132),
                                        0.023,  0.018,  0.0135, vec3(0.110, -0.282, 0.124), vec3( 0.096, -0.330, 0.070), 0.017);
        vec2 t4 = dl_sdDewclaw(qt, vec3(-0.036, -0.026, -0.022), vec3(-0.070, -0.086, -0.064),
                               0.021, 0.0155, vec3(-0.082, -0.148, -0.074), vec3(-0.064, -0.190, -0.030), 0.017);

        vec2 toes = dl_minMat(dl_minMat(t1, t2), dl_minMat(t3, t4));
        if (toes.y == DL_MAT_SKIN && res.y == DL_MAT_SKIN) res.x = dl_smin(res.x, toes.x, 0.012);
        else res = dl_minMat(res, toes);
    }
    return res;
}

// --- True 6-Bone Parametric Wing + Live Stretched Membrane SDF (ZERO Rigid-Body Warp!) ---
vec2 dr_sdWingSideSkel(
    vec3 q,
    vec3 wSh, vec3 wEl, vec3 wWr, vec3 wFl,
    vec3 f1m, vec3 f1t, vec3 f2m, vec3 f2t,
    vec3 f3m, vec3 f3t, vec3 f4m, vec3 f4t,
    vec3 bMin, vec3 bMax
) {
    float dBox = sdBox(q - 0.5 * (bMin + bMax), 0.5 * (bMax - bMin));
    if (dBox > 0.10) return vec2(dBox, 1.0);

    // 1. Live Wing Humerus (Shoulder -> Elbow) & Forearm (Elbow -> Wrist)
    float dArm = dw_sdTaperedSeg(q, wSh, wEl, 0.095, 0.058);
    dArm = dw_smin(dArm, dw_sdTaperedSeg(q, wEl, wWr, 0.058, 0.041), 0.026);
    if (dArm < 0.030) dArm -= dw_armScaleRelief(q);

    // 2. Curved Wing-Thumb Claw crowning live wrist apex
    vec3 wrUp = normalize(wWr - wEl + vec3(0.0, 0.25, 0.25));
    float dClaws = dw_sdTaperedSeg(q, wWr, wWr + wrUp * 0.095, 0.020, 0.008);
    dClaws = dw_smin(dClaws, dw_sdTaperedSeg(q, wWr + wrUp * 0.095, wWr + wrUp * 0.16 + vec3(0.02, -0.02, 0.04), 0.008, 0.0026), 0.005);

    // 3. 4 Live Articulated Fanning/Folding Wing Fingers!
    float c1, c2, c3, c4;
    float dF1 = dw_sdFingerBone(q, wWr, f1m, f1t, 0.036, 0.0110, c1);
    float dF2 = dw_sdFingerBone(q, wWr, f2m, f2t, 0.031, 0.0100, c2);
    float dF3 = dw_sdFingerBone(q, wWr, f3m, f3t, 0.027, 0.0095, c3);
    float dF4 = dw_sdFingerBone(q, wWr, f4m, f4t, 0.024, 0.0090, c4);

    float dBones = dArm;
    dBones = dw_smin(dBones, dF1, 0.024);
    dBones = dw_smin(dBones, dF2, 0.022);
    dBones = dw_smin(dBones, dF3, 0.020);
    dBones = dw_smin(dBones, dF4, 0.018);
    dClaws = min(dClaws, min(min(c1, c2), min(c3, c4)));

    // 4. Live Stretched, Scalloped, Tension-Pleated Patagium Membrane Panels!
    float dM1 = dw_sdMembranePanel(q, wWr, f1m, f1t, wWr, f2m, f2t, 0.30, 0.046);
    float dM2 = dw_sdMembranePanel(q, wWr, f2m, f2t, wWr, f3m, f3t, 0.31, 0.050);
    float dM3 = dw_sdMembranePanel(q, wWr, f3m, f3t, wWr, f4m, f4t, 0.30, 0.046);
    float dM4 = dw_sdMembranePanel(q, wWr, f4m, f4t, wWr, wEl, wFl, 0.26, 0.040);

    float dMem = min(min(dM1, dM2), min(dM3, dM4));
    if (dMem < 0.024) {
        vec3 vp = dw_veinPattern(q - wWr + DW_WRIST);
        dMem -= vp.x * 0.0024 + vp.y * 0.0009 + vp.z * 0.0014;
    }
    dMem *= 0.80;

    vec2 res = vec2(dBones, 1.0);
    if (dClaws < res.x) res = vec2(dClaws, 3.0);
    if (dMem < res.x)   res = vec2(dMem, 4.0);
    return res;
}

vec2 dr_remapMat(vec2 dm) {
    return vec2(dm.x, dm.y + 10.0);
}

vec2 dr_sminMat(vec2 a, vec2 b, float k) {
    float h = clamp(0.5 + 0.5 * (b.x - a.x) / k, 0.0, 1.0);
    float d = mix(b.x, a.x, h) - k * h * (1.0 - h);
    float m = (a.x < b.x) ? a.y : b.y;
    return vec2(d, m);
}

vec2 dr_opU(vec2 a, vec2 b) {
    return (a.x < b.x) ? a : b;
}

// ============================================================================
// EXPORTED 35-BONE ARTICULATED DRAGON WORLD SDF
// ============================================================================
vec2 dr_sdDragonWorld(vec3 pWorld) {
    float dBound = length(pWorld - gDrRootPos) - gDrBoundR;
    if (dBound > 0.25) return vec2(dBound, DR_MAT_SCALES);

    vec3 q = dr_toLocal(pWorld);

    // 1. Live 7-Bone S-Curved Neck, Muscular Torso & Whip Tail
    vec3 qb = dr_poseBodySpace(q);
    vec2 res = dr_remapMat(db_sdDragonBody(qb));

    // 2. Sculpted Dragon Head anchored to live animated neck tip gDrHeadPosLive!
    vec3 ph = dr_poseHeadSpace(q);
    if (length(ph) - 1.08 < res.x + 0.08) {
        vec2 head = dr_remapMat(dh_sdDragonHead(ph));
        if (head.y > 12.5) res = dr_opU(res, head);
        else               res = dr_sminMat(res, head, 0.055);
    }

    // 3. Independent Left & Right 4-Bone FK/IK Forelegs & Hindlegs (x >= 0 mirrored per side!)
    vec3 qSym = vec3(abs(q.x), q.y, q.z);
    bool isRight = (q.x >= 0.0);

    vec2 fore = dr_remapMat(isRight
        ? dr_sdForelegSkel(qSym, gFR_sh, gFR_el, gFR_wr, gFR_handAng, gFR_curl)
        : dr_sdForelegSkel(qSym, gFL_sh, gFL_el, gFL_wr, gFL_handAng, gFL_curl));
    if (fore.y > 12.5) res = dr_opU(res, fore);
    else               res = dr_sminMat(res, fore, 0.055);

    vec2 hind = dr_remapMat(isRight
        ? dr_sdHindlegSkel(qSym, gHR_hip, gHR_kn, gHR_hk, gHR_pw, gHR_footAng, gHR_curl)
        : dr_sdHindlegSkel(qSym, gHL_hip, gHL_kn, gHL_hk, gHL_pw, gHL_footAng, gHL_curl));
    if (hind.y > 12.5) res = dr_opU(res, hind);
    else               res = dr_sminMat(res, hind, 0.055);

    // 4. Independent Left & Right 6-Bone FK Wings + Live Stretched Membrane!
    vec2 wings = dr_remapMat(isRight
        ? dr_sdWingSideSkel(qSym, gWR_sh, gWR_el, gWR_wr, gWR_fl,
                            gWR_f1m, gWR_f1t, gWR_f2m, gWR_f2t, gWR_f3m, gWR_f3t, gWR_f4m, gWR_f4t,
                            gWR_bMin, gWR_bMax)
        : dr_sdWingSideSkel(qSym, gWL_sh, gWL_el, gWL_wr, gWL_fl,
                            gWL_f1m, gWL_f1t, gWL_f2m, gWL_f2t, gWL_f3m, gWL_f3t, gWL_f4m, gWL_f4t,
                            gWL_bMin, gWL_bMax));
    if (wings.y > 12.5) res = dr_opU(res, wings);
    else                res = dr_sminMat(res, wings, 0.065);

    // Clean Lipschitz factor (zero heavy domain warping!)
    return vec2(res.x * DR_SCALE * 0.88, res.y);
}

// ============================================================================
// EXPORTED DRAGON MATERIAL SHADER (lit by Celestial Cloud City's golden sun!)
// ============================================================================
vec3 dr_shadeDragonInCity(vec3 pWorld, vec3 nWorld, vec3 vWorld, float matId,
                          vec3 sunDir, vec3 sunCol, vec3 hemi, vec3 envRefl, float ao, float sh) {
    vec3 q = dr_toLocal(pWorld);
    vec3 n = nWorld;
    float NoV = max(dot(n, vWorld), 0.001);

    // Material 15: Glowing Golden-Amber Slit-Pupil Eyes (mapped to live posed head space!)
    if (matId > 14.5) {
        vec3 ph = dr_poseHeadSpace(q);
        vec3 nL = gDrWorldToLcl * nWorld;
        nL.xz = rot2(-gDrHeadYaw) * nL.xz;
        nL.yz = rot2(DR_HEAD_PITCH - gDrHeadPitch) * nL.yz;
        vec3 vL = gDrWorldToLcl * vWorld;
        vL.xz = rot2(-gDrHeadYaw) * vL.xz;
        vL.yz = rot2(DR_HEAD_PITCH - gDrHeadPitch) * vL.yz;
        vec3 sL = gDrWorldToLcl * sunDir;
        sL.xz = rot2(-gDrHeadYaw) * sL.xz;
        sL.yz = rot2(DR_HEAD_PITCH - gDrHeadPitch) * sL.yz;
        return dh_shadeEye(ph, normalize(nL), normalize(vL), normalize(sL), sunCol * 0.55) * (0.78 + 0.22 * ao);
    }

    // Material 14: Translucent Golden-Backlit Wing Membrane (anchored to live wing wrist!)
    if (matId > 13.5 && matId < 14.5) {
        bool isRight = (q.x >= 0.0);
        vec3 wWr = isRight ? gWR_wr : gWL_wr;
        vec3 qw = vec3(abs(q.x), q.y, q.z) - wWr + DW_WRIST;
        vec3 nL = normalize(gDrWorldToLcl * nWorld);
        vec3 vL = normalize(gDrWorldToLcl * vWorld);
        vec3 sL = normalize(gDrWorldToLcl * sunDir);
        vec3 mem = dw_shadeWingMembrane(qw, nL, vL, sL);
        vec3 sunAdd = shadePBR(n, vWorld, sunDir, srgbToLinear(vec3(0.96, 0.74, 0.44)), 0.36, 0.0) * sunCol * sh * 0.25;
        return mem * (0.72 + 0.28 * ao) + sunAdd;
    }

    // Material 13: Ringed Keratin Horns, Talons & Golden Dorsal Crest Tips
    if (matId > 12.5 && matId < 13.5) {
        float grain = fbm(q * 20.0, 3, 2.0, 0.5) * 0.5 + 0.5;
        float isHorn = smoothstep(1.05, 1.35, q.y);
        vec3 hornDark = srgbToLinear(vec3(0.22, 0.16, 0.12));
        vec3 hornTip  = srgbToLinear(vec3(0.78, 0.62, 0.40));
        vec3 clawGold = srgbToLinear(vec3(0.88, 0.68, 0.34));
        vec3 alb = mix(clawGold, mix(hornDark, hornTip, 1.0 - smoothstep(-0.50, -0.05, q.z - gDrHeadPosLive.z)), isHorn);
        alb *= (0.86 + 0.26 * grain);
        float rough = mix(0.22, 0.35, grain);
        vec3 col = shadePBR(n, vWorld, sunDir, alb, rough, 0.18) * sunCol * sh * 0.62;
        col += alb * hemi * 0.48 * ao;
        col += envBRDFApprox(vec3(0.065), NoV, rough) * envRefl * (0.35 + 0.65 * ao);
        return col;
    }

    // Material 12: Ventral Ivory-Gold Chevron Belly & Throat Plates
    if (matId > 11.5 && matId < 12.5) {
        vec3 qb = dr_poseBodySpace(q);
        float scMask = db_bodyScaleMask(qb);
        vec3 plateCream = srgbToLinear(vec3(0.97, 0.91, 0.80));
        vec3 plateSeam  = srgbToLinear(vec3(0.44, 0.34, 0.26));
        vec3 alb = mix(plateSeam, plateCream, smoothstep(0.08, 0.62, scMask));
        float rough = mix(0.42, 0.24, scMask);
        vec3 col = shadePBR(n, vWorld, sunDir, alb, rough, 0.04) * sunCol * sh * 0.58;
        col += alb * hemi * 0.50 * pow(ao, 1.2);
        col += envBRDFApprox(vec3(0.05), NoV, rough) * envRefl * (0.32 + 0.68 * ao);
        return col;
    }

    // Material 11: 1000x Pearl-Ivory & Champagne-Gold Overlapping Dragon Scales
    vec3 qb = dr_poseBodySpace(q);
    float onBody = 1.0 - smoothstep(0.015, 0.055, abs(db_sdDragonBody(qb).x));
    float scaleRelief = mix(0.72, db_bodyScaleMask(qb), onBody);
    float microN = fbm(q * 28.0, 3, 2.0, 0.5) * 0.5 + 0.5;
    vec3 pearlBase  = srgbToLinear(vec3(0.93, 0.87, 0.77));
    vec3 goldRidge  = srgbToLinear(vec3(1.00, 0.86, 0.58));
    vec3 creviceCol = srgbToLinear(vec3(0.38, 0.30, 0.23));

    float dorsalGold = smoothstep(-0.1, 0.85, n.y) * 0.50 + smoothstep(0.8, 1.4, q.y) * 0.22;
    vec3 alb = mix(pearlBase, goldRidge, clamp(dorsalGold * (0.55 + 0.45 * microN), 0.0, 0.80));
    float aoCrev = pow(ao, 1.40);
    alb = mix(creviceCol, alb, clamp(0.30 + 0.70 * smoothstep(0.05, 0.55, scaleRelief) * aoCrev, 0.0, 1.0));
    float rough = mix(0.40, 0.20, scaleRelief * 0.70 + 0.30 * microN);

    vec3 col = shadePBR(n, vWorld, sunDir, alb, rough, 0.08) * sunCol * sh * 0.62;
    col += alb * hemi * 0.48 * aoCrev;
    col += envBRDFApprox(vec3(0.055), NoV, rough) * envRefl * (0.30 + 0.70 * aoCrev);

    float rim = pow(1.0 - NoV, 2.8) * (0.35 + 0.65 * max(dot(-vWorld, sunDir), 0.0));
    col += vec3(1.45, 0.88, 0.34) * rim * 0.38 * aoCrev;
    return col;
}


// ============================================================================
// MASTER FUSED SCENE SDF — Endless Seamless Loop (period = 48.0m along +Z)
// ============================================================================
vec2 masterOpU(vec2 a, vec2 b) {
    return (a.x < b.x) ? a : b;
}

vec2 map(vec3 p) {
#if DRAGON_STUDIO == 1
    // Fast Dragon-Only Studio Preview: articulated dragon + clean marble floor at y = 0.0!
    vec2 res = vec2(p.y, 1.0);
    float dDrBound = length(p - gDrRootPos) - gDrBoundR;
    if (dDrBound < res.x) {
        res = masterOpU(res, dr_sdDragonWorld(p));
    }
    return res;
#else
    // 1. Curved Gothic Marble & Gold Bridge + Crystal-Pedestal Gold Lanterns
    vec2 res = sdBridge(p);

    // 2. 100x Grand Gothic-Baroque Cathedral Palace Nave along the left cloud canyon
    // Exact conservative AABB lower-bound skip against current best distance res.x!
    float lx = p.x - bridgeCenterX(p.z);
    float palLx = lx + PALACE_OFFSET_X;
    float dPalBound = sdBox(vec2(palLx + 9.8, p.y - 6.5), vec2(8.3, 22.2)) * BRIDGE_LIP_SCALE;
    if (dPalBound < res.x) {
        vec2 pal = sdPalace(vec3(palLx, p.y, p.z));
        pal.x *= BRIDGE_LIP_SCALE;
        res = masterOpU(res, pal);
    }

    // 3. Periodic Floating Rocky Islands crowned with Golden-Spired Citadels
    float zRel = domRepeat(p.z - ISLAND_Z_OFFSET, LOOP_LEN);
    vec3 ip = vec3(p.x - ISLAND_XY.x, p.y - ISLAND_XY.y, zRel) / ISLAND_SCALE;
    float dIslBound = (length(ip - vec3(0.0, 3.5, 0.0)) - 17.5) * ISLAND_SCALE;
    if (dIslBound < res.x) {
        vec2 isl = sdFloatingCitadel(ip);
        isl.x *= ISLAND_SCALE;
        res = masterOpU(res, isl);
    }

    // 4. Articulated Cloud Palace Dragon (tightly bounded, zero cost outside dragon sphere!)
    float dDrBound = length(p - gDrRootPos) - gDrBoundR;
    if (dDrBound < res.x) {
        res = masterOpU(res, dr_sdDragonWorld(p));
    }

    return res;
#endif
}

// ============================================================================
// 100x PHOTOREALISTIC PBR MATERIALS, MICRO-BUMP NORMALS & CHANDELIER DEPTH
// ============================================================================

// Nearest lantern flame world position for O(1) warm candlelight
vec3 nearestLanternPos(vec3 p) {
    float zCell = floor(p.z / BRIDGE_POST_SPACING + 0.5) * BRIDGE_POST_SPACING;
    float lx = p.x - bridgeCenterX(zCell);
    float side = (lx >= 0.0) ? 1.92 : -1.92;
    return vec3(bridgeCenterX(zCell) + side, 1.258, zCell);
}

// High-contrast golden-hour environment reflection (warm champagne-gold zenith prevents green tint on gold!)
vec3 sampleEnvReflectionRich(vec3 r) {
    float ry = clamp(r.y, -1.0, 1.0);
    // Warm sunlit golden-hour atmospheric dome (no saturated blue that turns yellow gold green!)
    vec3 zenith   = vec3(0.46, 0.38, 0.32);
    vec3 midSky   = vec3(0.72, 0.54, 0.38);
    vec3 horizon  = vec3(1.95, 1.05, 0.38);
    vec3 cloudSea = vec3(0.36, 0.26, 0.20);

    vec3 env = mix(horizon, midSky, smoothstep(0.0, 0.28, ry));
    env = mix(env, zenith, smoothstep(0.24, 0.80, ry));
    env = mix(cloudSea, env, smoothstep(-0.22, 0.04, ry));

    // Warm dark-bronze cloud-belly reflection band (rich bronze contrast without greenish cast!)
    float cldBand = exp(-pow((ry - 0.18) * 6.5, 2.0)) * (0.45 + 0.55 * sin(r.x * 5.0 + r.z * 3.0));
    env = mix(env, vec3(0.16, 0.11, 0.08), cldBand * 0.52);

    // Blazing golden solar specular lobe
    float sunDot = max(dot(r, SUN_DIR), 0.0);
    env += SUN_COLOR * (0.38 * pow(sunDot, 10.0) + 4.8 * pow(sunDot, 128.0));
    return env;
}

// Procedural micro-bump normal perturbation per material (distance-faded to prevent aliasing)
vec3 applyMicroBump(vec3 p, vec3 n, float matId, float tHit) {
    float fade = 1.0 - smoothstep(14.0, 46.0, tHit);
    if (fade <= 0.001) return n;

    vec3 g = vec3(0.0);
    if (matId < 1.5) {
        // Marble: subtle slab-joint bevels + Calacatta vein relief + palace ashlar stone courses
        float lx = p.x - bridgeCenterX(p.z);
        float isDeck = (1.0 - smoothstep(0.0, 0.12, abs(p.y))) * (1.0 - smoothstep(1.3, 2.1, abs(lx)));
        if (isDeck > 0.5) {
            // Subtle per-slab slight tilt + vein micro-polish variation
            vec2 tileId = floor(vec2(lx * 0.9, p.z / 1.2));
            vec2 tilt = (hash22(tileId) - 0.5) * 0.016;
            vec3 vn = gradientNoiseD(vec2(lx * 2.4, p.z * 2.4));
            g = vec3(tilt.x + vn.y * 0.010, 0.0, tilt.y + vn.z * 0.010);
        } else {
            // Carved marble masonry courses + subtle chiseled stone grain
            float courseY = sin(p.y * 14.0);
            float courseZ = sin(p.z * 7.0);
            vec4 gn = gradientNoiseD(p * 4.5);
            g = vec3(gn.y, gn.z + courseY * 0.015, gn.w + courseZ * 0.008) * 0.032;
        }
    } else if (matId > 1.5 && matId < 2.5) {
        // Burnished antique 24k gold: fine chased/hammered metallic micro-grain
        vec4 gn = gradientNoiseD(p * 18.0);
        g = gn.yzw * 0.022;
    } else if (matId > 5.5 && matId < 6.5) {
        // Italian cypress: dense upward-sweeping conifer needle clusters
        vec4 gn = gradientNoiseD(p * 16.0);
        vec4 gn2 = gradientNoiseD(p * 34.0);
        g = (gn.yzw * 0.14 + gn2.yzw * 0.08);
    } else if (matId > 6.5 && matId < 7.5) {
        // White roses & hydrangeas: crisp multi-petal blossom folds
        vec4 gn = gradientNoiseD(p * 22.0);
        vec4 gn2 = gradientNoiseD(p * 44.0);
        g = (gn.yzw * 0.18 + gn2.yzw * 0.10);
    }

    return normalize(n + (g - n * dot(n, g)) * fade);
}

// Multi-scale Calacatta veined cream-white marble
void evalMarbleProps(vec3 p, out vec3 albedo, out float rough, out float isDeck) {
    float lx = p.x - bridgeCenterX(p.z);
    isDeck = (1.0 - smoothstep(0.0, 0.12, abs(p.y))) * (1.0 - smoothstep(1.3, 2.05, abs(lx)));

    vec3 q = p * 0.72;
    vec2 wq, wr;
    float warp = warpedFbm(q.xz + vec2(q.y * 0.48, -q.y * 0.34), 0.62, 4, wq, wr);
    float diag = q.x * 1.18 + q.z * 0.86 + q.y * 0.74 + 2.45 * warp;
    float v1 = abs(sin(diag * 2.5));
    float veinMajor = pow(1.0 - smoothstep(0.0, 0.22, v1), 3.0);
    float v2 = abs(sin(diag * 5.2 + 1.45 * turbulence(q.xz * 2.1 + q.y, 3)));
    float veinFine = pow(1.0 - smoothstep(0.0, 0.13, v2), 3.6);
    float goldFleck = pow(1.0 - smoothstep(0.0, 0.08, abs(sin(diag * 3.8 + 0.9 * warp))), 4.0);
    float veinMask = clamp(veinMajor * 0.85 + veinFine * 0.58, 0.0, 1.0);

    // Subtle per-slab warm/cool cream variation on the bridge deck
    vec2 tileId = floor(vec2(lx * 0.9, p.z / 1.2));
    float tileVar = (hash12(tileId) - 0.5) * 0.05 * isDeck;

    vec3 baseCream = srgbToLinear(vec3(0.93, 0.89, 0.82) + tileVar);
    vec3 slateVein = srgbToLinear(vec3(0.38, 0.36, 0.36));
    vec3 deepVein  = srgbToLinear(vec3(0.20, 0.19, 0.21));
    vec3 warmGoldV = srgbToLinear(vec3(0.68, 0.52, 0.30));

    albedo = mix(baseCream, slateVein, veinMask * 0.68);
    albedo = mix(albedo, deepVein, veinFine * 0.48);
    albedo = mix(albedo, warmGoldV, goldFleck * 0.22);

    // Subtle dark mortar line between bridge deck slabs
    if (isDeck > 0.5) {
        float seamZ = abs(domRepeat(p.z, 1.2));
        float seamDark = 1.0 - smoothstep(0.004, 0.014, seamZ);
        albedo *= (1.0 - 0.38 * seamDark);
    }

    // Mirror-polished bridge deck catches the blazing golden sun streak!
    rough = mix(0.26, 0.048, isDeck) + 0.055 * veinMask;
}

// Fast pixel-footprint-aware raymarcher (exact baseline hit threshold, zero quality loss)
vec3 fastRaymarch(vec3 ro, vec3 rd, float tmin, float tmax, float stepScale, float pixelAngle) {
    float t = tmin;
#if QUALITY <= 1
    const int RM_STEPS = 128;
    float epsScale = 0.00055;
#else
    const int RM_STEPS = 224;
    float epsScale = 0.0002;
#endif
    for (int i = ZERO; i < RM_STEPS; i++) {
        vec2 h = map(ro + rd * t);
        if (abs(h.x) < max(epsScale * t, 1e-5)) return vec3(t, h.y, float(i));
        t += h.x * stepScale;
        if (t > tmax) break;
    }
    return vec3(-1.0, -1.0, float(RM_STEPS));
}

// Fast conservative soft shadow: exact map() with 2.4m max step in open air (zero quality loss!)
float fastSoftShadow(vec3 ro, vec3 rd, float tmin, float tmax, float k) {
    float res = 1.0;
    float t = tmin;
    float ph = 1e10;
#if QUALITY <= 1
    const int SH_STEPS = 18;
    float minStep = 0.035;
#else
    const int SH_STEPS = 38;
    float minStep = 0.015;
#endif
    for (int i = ZERO; i < SH_STEPS; i++) {
        float h = map(ro + rd * t).x;
        if (h < 0.0005) return 0.0;
        float y = h * h / (2.0 * ph);
        float d = sqrt(max(h * h - y * y, 0.0));
        res = min(res, k * d / max(t - y, 1e-4));
        ph = h;
        t += clamp(h, minStep, 2.4);
        if (res < 0.005 || t > tmax) break;
    }
    res = clamp(res, 0.0, 1.0);
    return res * res * (3.0 - 2.0 * res);
}

// Unified 100x Golden-Hour PBR Material Shader
vec3 shadeScene(vec3 p, vec3 nGeo, vec3 v, float matId, float tHit) {
    vec3 n = applyMicroBump(p, nGeo, matId, tHit);

    float ao = calcAO(p, nGeo, clamp(0.15 + 0.004 * tHit, 0.15, 0.65));
    float sh = 1.0;
    // Skip shadow march on emissives, far surfaces, and back-facing non-translucent surfaces (zero quality loss!)
    bool isFoliage = (matId > 5.5 && matId < 7.5);
    if (tHit < 88.0 && matId != 4.0 && (isFoliage || dot(nGeo, SUN_DIR) > -0.04)) {
        sh = fastSoftShadow(p + nGeo * (0.012 + 0.0005 * tHit), SUN_DIR, 0.04, 28.0, 16.0);
    }

    // Nearest lantern warm point light (O(1) analytic, exact 20.0s loop harmonic)
    vec3 lPos = nearestLanternPos(p);
    vec3 toL = lPos - p;
    float lDist2 = dot(toL, toL);
    float lDist = sqrt(lDist2);
    vec3 lDir = toL / max(lDist, 1e-4);
    float flicker = 0.94 + 0.06 * sin(iTime * (TAU * 16.0 / 20.0) + lPos.z * 1.7);
    vec3 lanternLight = vec3(6.8, 3.0, 0.62) * flicker / (0.24 + 0.72 * lDist2);
    float lVis = 1.0 - smoothstep(1.5, 9.0, lDist);

    vec3 r = reflect(-v, n);
    float NoV = max(dot(n, v), 0.001);
    vec3 envRefl = sampleEnvReflectionRich(r);
    vec3 hemi = hemisphereLight(n, SKY_FILL, CLOUD_BOUNCE);

    // Materials 11..15: Articulated Cloud Palace Dragon (lit by the city's golden sun & sky!)
    if (matId > 10.5) {
        float shDr = 0.14 + 0.86 * fastSoftShadow(p + nGeo * 0.024, SUN_DIR, 0.032, 26.0, 14.0);
        return dr_shadeDragonInCity(p, nGeo, v, matId, SUN_DIR, SUN_COLOR, hemi, envRefl, ao, shDr);
    }

    // Material 3: Diamond-cut prismatic crystal pedestal (exported from Part 1!)
    if (matId > 2.5 && matId < 3.5) {
        float zCell = floor(p.z / BRIDGE_POST_SPACING + 0.5) * BRIDGE_POST_SPACING;
        float lx = p.x - bridgeCenterX(zCell);
        vec3 localP = vec3(abs(lx) - 1.92, p.y, p.z - zCell);
        vec3 crys = shadeCrystalFacet(localP, nGeo, v, SUN_DIR, LP_FLAME_CENTER);
        // Warm golden candlelight cascading down from the lantern into the upper facets
        float topWarm = smoothstep(0.20, 0.86, localP.y);
        crys += vec3(1.15, 0.52, 0.10) * topWarm * 0.48 * flicker;
        vec3 sunSpec = specularGGX(nGeo, v, SUN_DIR, 0.035, vec3(0.28)) * SUN_COLOR * sh * 2.1;
        return crys * (0.72 + 0.45 * ao) + sunSpec;
    }

    // Material 4: Glowing lantern flame & deep chandelier-lit Gothic cathedral interiors
    if (matId > 3.5 && matId < 4.5) {
        float lx = p.x - bridgeCenterX(p.z);
        bool isLanternFlame = (abs(lx) < 2.5 && p.y > 0.8 && p.y < 1.8);
        if (isLanternFlame) {
            float core = smoothstep(0.0, 0.82, NoV);
            vec3 flameCol = mix(vec3(8.5, 3.1, 0.35), vec3(22.0, 14.5, 5.2), core);
            return flameCol * flicker;
        }
        // Deep chandelier-lit Gothic stained-glass interior with leaded diamond quarries & parallax glow!
        float zBay = domRepeat(p.z, PALACE_BAY);
        // Parallax offset simulating a vaulted hall 2.2m behind the glass
        vec2 intUV = vec2(zBay - v.z * 0.85, p.y - v.y * 0.85);
        // Hanging chandelier burst in upper-center of each bay
        vec2 ch1 = intUV - vec2(0.0, 3.6);
        vec2 ch2 = intUV - vec2(0.0, 9.2);
        float chandGlow = exp(-dot(ch1, ch1) * 0.65) + exp(-dot(ch2, ch2) * 0.45);
        // Warm candlelit stained-glass leaded diamond lattice
        float d1 = abs(sin((p.y + p.z) * 7.5));
        float d2 = abs(sin((p.y - p.z) * 7.5));
        float lead = smoothstep(0.06, 0.16, min(d1, d2));
        // Vertical interior pillar shadow rhythm behind the glass
        float vaultShadow = 0.48 + 0.52 * smoothstep(0.15, 1.4, abs(intUV.x));
        vec3 deepAmber = vec3(0.24, 0.055, 0.006);
        vec3 warmGold  = vec3(2.35, 0.76, 0.085);
        vec3 brightCh  = vec3(5.6, 2.35, 0.30);
        vec3 glassCol = mix(deepAmber, warmGold, clamp(0.28 + 0.72 * chandGlow, 0.0, 1.0));
        glassCol += brightCh * pow(chandGlow, 2.2) * 0.52;
        glassCol *= (0.28 + 0.72 * lead) * vaultShadow;
        vec3 spec = specularGGX(n, v, SUN_DIR, 0.09, vec3(0.08)) * SUN_COLOR * 0.55;
        return glassCol + spec + envRefl * 0.14;
    }

    // Material 8: Stratified craggy floating island rock (exported from Part 4!)
    if (matId > 7.5) {
        float zRel = domRepeat(p.z - ISLAND_Z_OFFSET, LOOP_LEN);
        vec3 ip = vec3(p.x - ISLAND_XY.x, p.y - ISLAND_XY.y, zRel) / ISLAND_SCALE;
        vec3 rock = shadeFloatingRock(ip, nGeo, v, SUN_DIR) * (0.50 + 0.50 * ao);
        // Crisp warm golden rim-light on sun-grazing crags
        float rim = pow(1.0 - NoV, 3.2) * max(dot(nGeo, SUN_DIR) * 0.5 + 0.5, 0.0);
        rock += vec3(1.15, 0.62, 0.22) * rim * 0.35;
        return rock;
    }

    // Material 1: Polished Calacatta Veined Cream-White Marble
    if (matId < 1.5) {
        vec3 albedo;
        float rough, isDeck;
        evalMarbleProps(p, albedo, rough, isDeck);
        // Grounded contact shadow beneath the dragon's 4 planted feet & body during perch!
        float drShadow = 1.0;
        if (isDeck > 0.5 && gDrPerchWeight > 0.01) {
            vec2 dFoot = p.xz - gDrRootPos.xz;
            float r2 = dot(dFoot, dFoot);
            drShadow = 1.0 - 0.58 * gDrPerchWeight * exp(-r2 * 1.45);
        }
        float aoCurve = pow(ao, 1.25) * drShadow;
        vec3 col = shadePBR(n, v, SUN_DIR, albedo, rough, 0.0) * SUN_COLOR * sh * drShadow;
        col += shadePBR(n, v, lDir, albedo, rough, 0.0) * lanternLight * lVis;
        col += albedo * hemi * 0.32 * aoCurve;
        vec3 envSpec = envBRDFApprox(vec3(0.065), NoV, rough) * envRefl;
        col += envSpec * (0.30 + 0.70 * aoCurve) * mix(1.0, 1.45, isDeck);
        // Warm golden subsurface bounce on backlit marble edges
        col += vec3(0.75, 0.42, 0.16) * pow(1.0 - NoV, 3.4) * max(dot(-v, SUN_DIR), 0.0) * 0.28 * aoCurve;
        return col;
    }

    // Material 2: Hyper-Lustrous High-Contrast Cast 24k Antique Gold
    if (matId > 1.5 && matId < 2.5) {
        float pat = fbm(p.xz * 5.5 + p.y * 3.0, 3) * 0.5 + 0.5;
        // Crevice darkening creates authentic espresso-bronze recesses vs blazing 24k crests!
        float aoCrevice = pow(ao, 1.55);
        vec3 darkBronze = srgbToLinear(vec3(0.32, 0.18, 0.04));
        vec3 pureGold   = mix(srgbToLinear(vec3(0.92, 0.64, 0.17)), srgbToLinear(vec3(1.00, 0.84, 0.34)), pat);
        vec3 goldF0     = mix(darkBronze, pureGold, 0.35 + 0.65 * aoCrevice);
        float rough     = mix(0.11, 0.26, pat) + 0.12 * (1.0 - aoCrevice);

        vec3 col = shadePBR(n, v, SUN_DIR, goldF0, rough, 0.97) * SUN_COLOR * sh * 1.35;
        col += shadePBR(n, v, lDir, goldF0, rough, 0.97) * lanternLight * lVis * 1.65;
        vec3 envSpec = envBRDFApprox(goldF0, NoV, rough) * envRefl;
        col += envSpec * (0.22 + 0.78 * aoCrevice) * 1.25;
        col += goldF0 * hemi * 0.07 * aoCrevice;
        return col;
    }

    // Material 5: Jewel-Like Burnished Golden Glass Barrel Vault Roof
    if (matId > 4.5 && matId < 5.5) {
        vec3 glassF0    = srgbToLinear(vec3(1.00, 0.74, 0.24));
        vec3 darkAmber  = srgbToLinear(vec3(0.12, 0.06, 0.015));
        float rough     = 0.055;
        vec3 col = shadePBR(n, v, SUN_DIR, mix(darkAmber, glassF0, 0.60), rough, 0.86) * SUN_COLOR * sh * 1.85;
        vec3 envSpec = envBRDFApprox(glassF0, NoV, rough) * envRefl * 1.65;
        vec3 innerGlow = vec3(0.95, 0.44, 0.07) * (0.22 + 0.48 * pow(1.0 - NoV, 2.2));
        return col + envSpec * (0.35 + 0.65 * ao) + innerGlow;
    }

    // Material 6: Lush Sunlit Mediterranean Italian Cypress & Ivy Foliage
    if (matId > 5.5 && matId < 6.5) {
        float leafN = fbm(p * 11.0, 3, 2.0, 0.5) * 0.5 + 0.5;
        vec3 deepPine  = srgbToLinear(vec3(0.12, 0.24, 0.09));
        vec3 sunlitOlv = srgbToLinear(vec3(0.32, 0.48, 0.17));
        vec3 leafAlb   = mix(deepPine, sunlitOlv, leafN);
        float aoLeaf   = pow(ao, 0.75);
        float wrap     = wrapDiffuse(n, SUN_DIR, 0.55);
        vec3 col = leafAlb * SUN_COLOR * wrap * (0.30 + 0.70 * sh) * 0.85;
        col += leafAlb * (hemi * 0.95 + vec3(0.45, 0.36, 0.20) * 0.65) * aoLeaf;
        col += leafAlb * lanternLight * lVis * wrapDiffuse(n, lDir, 0.45) * 0.95;
        // Warm golden subsurface foliage translucency along sunlit edges
        float sss = pow(1.0 - NoV, 2.2) * max(dot(-v, SUN_DIR) * 0.5 + 0.5, 0.0);
        col += vec3(0.36, 0.48, 0.12) * sss * 0.65;
        return col;
    }

    // Material 7: Sculpted Multi-Floret White Roses & Hydrangeas
    float petN = fbm(p * 18.0, 3, 2.0, 0.5) * 0.5 + 0.5;
    vec3 coolInner = srgbToLinear(vec3(0.80, 0.81, 0.78));
    vec3 warmIvory = srgbToLinear(vec3(1.00, 0.98, 0.93));
    vec3 flwAlb = mix(coolInner, warmIvory, smoothstep(0.20, 0.85, petN));
    float aoFlw = pow(ao, 0.85);
    float wDiff = wrapDiffuse(n, SUN_DIR, 0.55);
    vec3 col = flwAlb * SUN_COLOR * wDiff * (0.35 + 0.65 * sh) * 0.72;
    col += flwAlb * (hemi * 0.85 + vec3(0.35, 0.28, 0.22) * 0.55) * aoFlw;
    col += flwAlb * lanternLight * lVis * 0.85;
    // Soft creamy petal translucency
    col += vec3(0.85, 0.72, 0.48) * pow(1.0 - NoV, 2.5) * 0.32;
    return col;
}

// Rich volumetric warm candlelight halos around the nearest 6 pairs of bridge lanterns
vec3 evalLanternHalos(vec3 ro, vec3 rd, float tMax) {
    vec3 glow = vec3(0.0);
    float zBase = floor(ro.z / BRIDGE_POST_SPACING) * BRIDGE_POST_SPACING;
    for (int i = 0; i < 6; i++) {
        float zL = zBase + float(i) * BRIDGE_POST_SPACING;
        float cx = bridgeCenterX(zL);
        for (int s = 0; s < 2; s++) {
            float side = (s == 0) ? -1.92 : 1.92;
            vec3 lp = vec3(cx + side, 1.258, zL);
            vec3 toP = lp - ro;
            float proj = dot(toP, rd);
            if (proj > 0.2 && proj < tMax + 0.22) {
                vec3 dVec = toP - rd * proj;
                float d2 = dot(dVec, dVec);
                float coreGlow = exp(-d2 * 44.0) * 0.95;
                float midGlow  = exp(-d2 * 9.5)  * 0.34;
                float wideAura = exp(-d2 * 1.9)  * 0.085;
                float atten = 1.0 / (1.0 + 0.014 * proj * proj);
                glow += (vec3(2.8, 1.45, 0.36) * coreGlow
                       + vec3(1.85, 0.78, 0.16) * midGlow
                       + vec3(1.20, 0.50, 0.10) * wideAura) * atten;
            }
        }
    }
    return glow;
}

// Subtle drifting golden dust motes sparkling in the sunbeams over the bridge (100% 20s periodic!)
vec3 evalSunbeamMotes(vec3 ro, vec3 rd, float tMax) {
    vec3 motes = vec3(0.0);
    float phase = iTime * (TAU / 20.0);
    float zStart = floor(ro.z / 4.0) * 4.0;
    for (int i = 0; i < 10; i++) {
        float zi = zStart + float(i) * 2.4 + 1.2;
        float id = mod(floor(zi / 2.4), 20.0);
        vec3 h = hash33(vec3(id, 17.0, 41.0));
        float cx = bridgeCenterX(zi);
        vec3 mp = vec3(
            cx + (h.x - 0.5) * 4.4 + 0.28 * sin(phase + h.y * TAU),
            0.75 + h.y * 2.6 + 0.18 * cos(phase * 2.0 + h.z * TAU),
            zi
        );
        vec3 toM = mp - ro;
        float proj = dot(toM, rd);
        if (proj > 1.0 && proj < min(tMax, 24.0)) {
            vec3 dVec = toM - rd * proj;
            float d2 = dot(dVec, dVec);
            float r2 = 0.00045 * (1.0 + 0.18 * proj);
            float spark = exp(-d2 / r2) * (0.55 + 0.45 * sin(phase * 3.0 + h.x * TAU));
            motes += vec3(3.2, 2.2, 0.95) * spark / (1.0 + 0.06 * proj * proj);
        }
    }
    return motes;
}

// ============================================================================
// CAMERA & SINGLE-SAMPLE RENDER PIPELINE
// ============================================================================
vec3 renderSample(vec2 fragCoord) {
    vec2 uv = (2.0 * fragCoord - iResolution.xy) / iResolution.y;
    float pixelAngle = 2.0 / (iResolution.y * CAM_FOCAL);

    // Endless seamless forward glide along the curved bridge (period = 48.0m / 2.4 = 20.0s)
    float camZ = mod(iTime * CAM_SPEED, LOOP_LEN) + CAM_Z0;
    float cx = bridgeCenterX(camZ);
    vec3 ro = vec3(cx + 0.18, 1.98, camZ);
    float lookZ = camZ + 13.5;
    vec3 ta = vec3(bridgeCenterX(lookZ) - 0.35, 1.72, lookZ);
    float focal = CAM_FOCAL;

#if DRAGON_CAM == 1
    // Diagnostic Side-View Perch Camera (inspects 4-foot marble deck contact, tail & rail clearance!)
    float px = bridgeCenterX(DR_Z_PERCH);
    ro = vec3(px + 4.35, 1.05, DR_Z_PERCH - 0.15);
    ta = vec3(px, 0.78, DR_Z_PERCH);
    focal = 1.65;
#elif DRAGON_CAM == 2
    // Diagnostic Paired Front (left) + Side (right) Split-Screen Camera (matches capture-reference.png!)
    bool isRightPane = (fragCoord.x >= 0.5 * iResolution.x);
    vec2 localFrag = vec2(isRightPane ? (fragCoord.x - 0.5 * iResolution.x) : fragCoord.x, fragCoord.y);
    vec2 paneRes = vec2(0.5 * iResolution.x, iResolution.y);
    uv = (2.0 * localFrag - paneRes) / paneRes.y;
    mat3 drBasis = transpose(gDrWorldToLcl); // columns: right, up, fwd
    ta = gDrRootPos + drBasis[1] * 0.05;
    ro = isRightPane ? (ta + drBasis[0] * 4.95) : (ta + drBasis[2] * 4.95);
    focal = 1.65;
#elif DRAGON_CAM == 3
    // Steady 3/4 Tracking Close-Up (fixed world offset, zero roll/shake — reads wingtips, tail & bank!)
    ta = gDrRootPos + vec3(0.0, -0.10, -0.10);
    ro = gDrRootPos + vec3(3.65, 0.72, 2.25);
    focal = 1.62;
#elif DRAGON_CAM == 4
    // Completely Stationary Fixed Bridge Close-Up (inside walkway — unobstructed view of all 4 feet & marble deck!)
    float px = bridgeCenterX(DR_Z_PERCH);
    float camZ4 = DR_Z_PERCH + 3.45;
    ta = vec3(px - 0.05, 0.85, DR_Z_PERCH - 0.10);
    ro = vec3(bridgeCenterX(camZ4) + 1.35, 1.42, camZ4);
    focal = 1.42;
#elif DRAGON_CAM == 5
    // Studio Side-3/4 Tracking Camera (frames full snout-to-whip-tail & wingtips cleanly!)
    ta = gDrRootPos + vec3(0.0, -0.05, -0.45);
    ro = gDrRootPos + vec3(4.85, 0.85, 1.85);
    focal = 1.55;
#elif DRAGON_CAM == 6
    // Stationary Studio Side-3/4 Ground Camera (zero camera motion — reads 4-foot plant, knee/hock bend & sit-charge!)
    float px6 = bridgeCenterX(DR_Z_PERCH);
    ta = vec3(px6, 1.05, DR_Z_PERCH - 0.25);
    ro = vec3(px6 + 4.95, 1.35, DR_Z_PERCH + 1.95);
    focal = 1.48;
#elif DRAGON_CAM == 7
    // 30-Second Continuous Multi-Angle Director's Camera (6 smooth C2-blended cinematic angles!)
    float td = mod(iTime, 30.0);
    // Shot 1 (0.0..5.2s): Grand Bridge Glide revealing dragon cruising in open sky
    float cz1 = mod(iTime * CAM_SPEED, LOOP_LEN) + CAM_Z0;
    vec3 ro1 = vec3(bridgeCenterX(cz1) + 0.25, 2.05, cz1);
    vec3 ta1 = mix(vec3(bridgeCenterX(cz1 + 13.5) - 0.30, 1.85, cz1 + 13.5),
                   gDrRootPos + vec3(0.0, 0.0, 0.3), dr_ease(1.8, 4.6, td) * 0.72);

    // Shot 2 (5.2..9.8s): Sweeping Aerial Wingman Orbit around Banked S-Turn (palace & bridge behind!)
    float u2 = dr_ease(5.0, 9.8, td);
    float ang2 = mix(0.62, -0.88, u2);
    vec3 ro2 = gDrRootPos + vec3(4.35 * cos(ang2) + 0.9, mix(1.05, 0.35, u2), 4.15 * sin(ang2));
    vec3 ta2 = gDrRootPos + vec3(0.0, -0.08, -0.15);

    // Shot 3 (9.8..13.4s): Low Sweeping Bridge-Walkway Crane (Braking Flare -> Staggered Touchdown -> Fold!)
    float u3 = dr_ease(9.8, 13.4, td);
    float cz3 = mix(DR_Z_PERCH + 4.05, DR_Z_PERCH + 3.25, u3);
    vec3 ro3 = vec3(bridgeCenterX(cz3) + mix(1.22, 1.32, u3), mix(1.18, 1.45, u3), cz3);
    vec3 ta3 = mix(gDrRootPos + vec3(0.0, -0.10, 0.0), vec3(bridgeCenterX(DR_Z_PERCH), 0.92, DR_Z_PERCH), 0.45);

    // Shot 4 (13.4..16.4s): Side-Orbit Pullback over Cloud Canyon (Sit-Back Power Coil -> Catapult Launch!)
    float u4 = dr_ease(13.4, 16.4, td);
    float cz4 = mix(DR_Z_PERCH + 3.25, DR_Z_PERCH + 1.10, u4);
    vec3 ro4 = vec3(bridgeCenterX(cz4) + mix(1.32, 4.85, u4), mix(1.45, 2.75, u4), cz4);
    vec3 ta4 = gDrRootPos + vec3(0.0, 0.05, 0.15);

    // Shot 5 (16.4..22.5s): High Cathedral Overlook & Diving Chase (Climb-Out across 20s loop into Fly-Through!)
    float u5 = dr_ease(16.4, 22.5, td);
    vec3 ro5 = gDrRootPos + vec3(mix(5.2, 3.6, u5), mix(2.3, 1.35, u5), mix(-4.8, -5.4, u5));
    vec3 ta5 = mix(gDrRootPos + vec3(-0.6, -0.25, 1.2), vec3(bridgeCenterX(gDrRootPos.z + 10.0), 2.5, gDrRootPos.z + 10.0), 0.25);

    // Shot 6 (22.5..30.0s): Low Cloud-Sea Upward Hero Shot -> Sweeping Return onto Golden Bridge!
    float u6 = dr_ease(22.5, 30.0, td);
    float cz6 = mod(iTime * CAM_SPEED, LOOP_LEN) + CAM_Z0;
    vec3 ro6a = gDrRootPos + vec3(4.9, -1.35, 3.4);
    vec3 ro6b = vec3(bridgeCenterX(cz6) + 0.25, 2.05, cz6);
    vec3 ro6  = mix(ro6a, ro6b, dr_ease(25.8, 29.8, td));
    vec3 ta6a = gDrRootPos + vec3(0.0, 0.25, 0.2);
    vec3 ta6b = vec3(bridgeCenterX(cz6 + 13.5) - 0.30, 1.85, cz6 + 13.5);
    vec3 ta6  = mix(ta6a, ta6b, dr_ease(26.0, 29.8, td));

    // Seamless C2 multi-shot blending (never stops the live scene!)
    float b12 = dr_ease(4.6, 5.8, td);
    float b23 = dr_ease(9.2, 10.4, td);
    float b34 = dr_ease(13.1, 14.0, td);
    float b45 = dr_ease(15.9, 17.0, td);
    float b56 = dr_ease(21.8, 23.2, td);

    ro = mix(ro1, ro2, b12);
    ta = mix(ta1, ta2, b12);
    ro = mix(ro,  ro3, b23);
    ta = mix(ta,  ta3, b23);
    ro = mix(ro,  ro4, b34);
    ta = mix(ta,  ta4, b34);
    ro = mix(ro,  ro5, b45);
    ta = mix(ta,  ta5, b45);
    ro = mix(ro,  ro6, b56);
    ta = mix(ta,  ta6, b56);
    // Keep camera safely above marble deck & bridge railings during wide sweeps
    ro.y = max(ro.y, 1.15);
    focal = mix(1.26, 1.42, b12 * (1.0 - b45));
#endif

    vec3 camFwd   = normalize(ta - ro);
    vec3 camRight = normalize(cross(vec3(0.0, 1.0, 0.0), camFwd));
    vec3 camUp    = cross(camFwd, camRight);
    vec3 rd = normalize(camRight * uv.x + camUp * uv.y + camFwd * focal);

    // 1. Primary SDF raymarch with exact analytic vertical ceiling/floor tMax clipping!
    float tMax = 155.0;
    if (rd.y > 1e-4) {
        tMax = min(tMax, (29.2 - ro.y) / rd.y);
    } else if (rd.y < -1e-4) {
        tMax = min(tMax, (-16.2 - ro.y) / rd.y);
    }
    vec3 hit = fastRaymarch(ro, rd, 0.05, tMax, 0.85, pixelAngle);
    float tHit = hit.x;
    float matId = hit.y;
    float steps = hit.z;

    // Debug views (shader-skills DEBUG_MODE contract)
#if DEBUG_MODE == 1
    return debugDistance(map(ro + rd * (tHit > 0.0 ? tHit : 12.0)).x);
#elif DEBUG_MODE == 2
    if (tHit > 0.0) {
        vec3 p = ro + rd * tHit;
        return debugNormal(calcNormal(p, 0.0006 * tHit));
    }
    return vec3(0.05);
#elif DEBUG_MODE == 3
    return (tHit > 0.0) ? debugIdColor(matId) : vec3(0.08);
#elif DEBUG_MODE == 4
    return debugHeat(steps / float(RAYMARCH_MAX_STEPS));
#endif

#if DRAGON_STUDIO == 1
    // Fast Studio Sky & Shading (zero volumetric clouds/palace -> renders 480p clips in ~4 seconds!)
    vec3 sCol = mix(vec3(0.45, 0.52, 0.64), vec3(0.18, 0.28, 0.48), clamp(rd.y * 1.4 + 0.15, 0.0, 1.0));
    sCol += vec3(0.85, 0.52, 0.22) * pow(max(dot(rd, SUN_DIR), 0.0), 6.0) * 0.45;
    if (tHit > 0.0) {
        vec3 p = ro + rd * tHit;
        vec3 n = calcNormal(p, max(0.0005, 0.00045 * tHit));
        vec3 v = -rd;
        if (matId > 10.5) {
            float ao = calcAO(p, n, 0.16);
            float shDr = 0.20 + 0.80 * fastSoftShadow(p + n * 0.024, SUN_DIR, 0.032, 16.0, 12.0);
            vec3 hemi = hemisphereLight(n, SKY_FILL * 1.4, CLOUD_BOUNCE * 1.2);
            vec3 envRefl = sampleEnvReflectionRich(reflect(-v, n));
            sCol = dr_shadeDragonInCity(p, n, v, matId, SUN_DIR, SUN_COLOR, hemi, envRefl, ao, shDr);
        } else {
            // Crisp reference marble studio grid floor at y = 0.0 (fast analytic shadow, zero bounding-sphere artifact!)
            vec2 g = abs(fract(p.xz * 1.0 - 0.5) - 0.5) / 0.025;
            float gridLine = 1.0 - min(min(g.x, g.y), 1.0);
            vec3 floorAlb = mix(srgbToLinear(vec3(0.76, 0.73, 0.68)), srgbToLinear(vec3(0.48, 0.45, 0.42)), gridLine * 0.35);
            // Grounded contact shadow directly beneath the dragon on the marble floor
            vec2 dDr = p.xz - gDrRootPos.xz;
            float hFade = exp(-max(gDrRootPos.y - 0.8, 0.0) * 0.35);
            float shG = 1.0 - 0.58 * hFade * exp(-dot(dDr, dDr) * 0.65);
            vec3 floorCol = floorAlb * (SUN_COLOR * max(dot(n, SUN_DIR), 0.0) * shG * 0.32 + vec3(0.32, 0.36, 0.44));
            float fog = 1.0 - exp(-tHit * 0.022);
            sCol = mix(floorCol, sCol, fog);
        }
    }
    sCol *= EXPOSURE;
    sCol = tonemapAgX(sCol);
    return sCol;
#endif

    // 2, 3 & 4. Optimal zero-loss branching:
    //   - Solid hits (tHit > 0): shade solid, skip upper sky completely; only march cloud sea if hitY < CLD_SEA_TOP!
    //   - Below-horizon miss (tHit < 0, rd.y < -0.015): march cloud sea FIRST; only evaluate upper sky if cloudTrans > 0.01!
    //   - Above-horizon sky (tHit < 0, rd.y >= -0.015): evaluate upper sky, skip cloud sea if rd.y >= 0.0!
    vec3 col = vec3(0.0);
    float solidT = CLD_MAX_DIST;
    if (tHit > 0.0) {
        solidT = tHit;
        vec3 p = ro + rd * tHit;
        vec3 n = calcNormal(p, max(0.00045, 0.00042 * tHit));
        vec3 v = -rd;
        vec3 solidCol = shadeScene(p, n, v, matId, tHit);

#if DEBUG_MODE == 5
        return vec3(calcAO(p, n, 0.25));
#elif DEBUG_MODE == 6
        return solidCol;
#endif
        col = applyAerialPerspective(solidCol, tHit, rd, SUN_DIR);
        if (rd.y < 0.0 && p.y < CLD_SEA_TOP) {
            float cloudTrans = 1.0;
            marchCloudSea(ro, rd, 0.2, solidT, SUN_DIR, fragCoord, col, cloudTrans);
        }
    } else if (rd.y < -0.015) {
        float cloudTrans = 1.0;
        marchCloudSea(ro, rd, 0.2, CLD_MAX_DIST, SUN_DIR, fragCoord, col, cloudTrans);
        if (cloudTrans > 0.01) {
            vec3 skyCol = renderSkyAndUpperClouds(rd, SUN_DIR, pixelAngle);
            col += cloudTrans * skyCol;
        }
    } else {
        col = renderSkyAndUpperClouds(rd, SUN_DIR, pixelAngle);
        if (rd.y < 0.0) {
            float cloudTrans = 1.0;
            marchCloudSea(ro, rd, 0.2, CLD_MAX_DIST, SUN_DIR, fragCoord, col, cloudTrans);
        }
    }

    // 5. Rich warm volumetric halos around bridge lanterns + drifting golden sunbeam motes
    if (rd.y < 0.36) {
        col += evalLanternHalos(ro, rd, solidT);
    }
    if (abs(rd.y) < 0.55) {
        col += evalSunbeamMotes(ro, rd, solidT);
    }

    // 6. Subtle golden solar lens bloom when looking toward the low sun
    float sunAlign = max(dot(rd, SUN_DIR), 0.0);
    col += vec3(0.62, 0.34, 0.10) * pow(sunAlign, 8.0) * 0.34;

    // 7. Linear HDR exposure, gentle photographic vignette & AgX Punchy tonemapping
    col *= EXPOSURE;
    col *= mix(1.0, vignette(uv, CAM_FOCAL), 0.30);
    col = tonemapAgX(col);
    return col;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    // Compute dragon world flight path & local articulated pose ONCE per frame!
    dr_updatePose(iTime, FORCE_LANDING != 0);

    vec3 col = vec3(0.0);
#if QUALITY >= 3
    for (int i = ZERO; i < 4; i++) {
        col += renderSample(fragCoord + aaOffset(i));
    }
    col *= 0.25;
#else
    col = renderSample(fragCoord);
#endif
    col = linearToSrgb(clamp(col, 0.0, 1.0));
    col += ditherTPDF(fragCoord, 1);
    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
