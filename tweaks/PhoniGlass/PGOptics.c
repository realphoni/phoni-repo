#include "PGOptics.h"
#include <math.h>
#include <string.h>

static float clamp(float x, float lo, float hi) { return fminf(hi, fmaxf(lo, x)); }
static float sample(PGTexture src, float u, float v, unsigned channel) {
    float x = clamp(u * src.width - 0.5f, 0, (float)src.width - 1);
    float y = clamp(v * src.height - 0.5f, 0, (float)src.height - 1);
    size_t x0 = (size_t)x, y0 = (size_t)y;
    size_t x1 = x0 + 1 < src.width ? x0 + 1 : x0, y1 = y0 + 1 < src.height ? y0 + 1 : y0;
    float fx = x - x0, fy = y - y0;
    float top = src.rgba[y0 * src.stride + x0 * 4 + channel] * (1 - fx) + src.rgba[y0 * src.stride + x1 * 4 + channel] * fx;
    float bottom = src.rgba[y1 * src.stride + x0 * 4 + channel] * (1 - fx) + src.rgba[y1 * src.stride + x1 * 4 + channel] * fx;
    return top * (1 - fy) + bottom * fy;
}
bool PGRenderRefraction(PGTexture src, uint8_t *dst, size_t length, size_t width, size_t height, PGOptics p) {
    if (!src.rgba || !dst || !src.width || !src.height || src.width > 4096 || src.height > 4096 ||
        src.stride < src.width * 4 || src.stride > SIZE_MAX / src.height || src.length < src.stride * src.height ||
        !width || !height || width > 2048 || height > 2048 || width * height > 262144 || length < width * height * 4) return false;
    float fields[] = {p.width,p.height,p.radius,p.band,p.amount,p.opacity,p.a,p.b,p.c,p.d,p.tx,p.ty,p.bodyOpacity,p.magnification};
    for (unsigned i = 0; i < sizeof(fields) / sizeof(fields[0]); ++i) if (!isfinite(fields[i])) return false;
    if (p.width < 4 || p.height < 4 || p.width > 4096 || p.height > 4096 || p.band <= 0 || p.band > 64 || p.amount < 0 || p.amount > 12 || p.bodyOpacity < 0 || p.bodyOpacity > 1 || p.magnification < 1 || p.magnification > 1.15f) return false;
    // Reject absurd external transforms before multiplication can overflow coordinates.
    if (fabsf(p.a) > 16 || fabsf(p.b) > 16 || fabsf(p.c) > 16 || fabsf(p.d) > 16 || fabsf(p.tx) > 16 || fabsf(p.ty) > 16) return false;
    memset(dst, 0, width * height * 4);
    if (p.amount == 0 || p.opacity <= 0) return true;
    float radius = clamp(p.radius, 0, fminf(p.width, p.height) * 0.5f);
    float band = fminf(p.band, fminf(p.width, p.height) * 0.45f);
    // This bound keeps the edge mapping monotone instead of folding texture coordinates.
    float amount = fminf(p.amount, band * 0.45f), opacity = clamp(p.opacity, 0, 1);
    float pixel = fmaxf(p.width / width, p.height / height);
    for (size_t y = 0; y < height; ++y) for (size_t x = 0; x < width; ++x) {
        float px = (x + 0.5f) * p.width / width, py = (y + 0.5f) * p.height / height;
        float cx = px - p.width * 0.5f, cy = py - p.height * 0.5f;
        float qx = fabsf(cx) - (p.width * 0.5f - radius), qy = fabsf(cy) - (p.height * 0.5f - radius);
        float ox = fmaxf(qx, 0), oy = fmaxf(qy, 0), outside = sqrtf(ox * ox + oy * oy);
        float distance = outside + fminf(fmaxf(qx, qy), 0) - radius;
        if (distance > pixel * 0.5f || (distance <= -band && p.bodyOpacity == 0)) continue;
        float nx = 0, ny = 0;
        if (outside > 0.00001f) { nx = ox / outside; ny = oy / outside; }
        else if (qx > qy) nx = 1; else ny = 1;
        nx = copysignf(nx, cx); ny = copysignf(ny, cy);
        float t = clamp(1 + distance / band, 0, 1);
        float shift = amount * t * t;
        float sx = p.width * 0.5f + cx / p.magnification - nx * shift;
        float sy = p.height * 0.5f + cy / p.magnification - ny * shift;
        float u = p.a * sx + p.c * sy + p.tx, v = p.b * sx + p.d * sy + p.ty;
        float coverage = clamp(0.5f - distance / pixel, 0, 1);
        float alpha = (p.bodyOpacity + (opacity - p.bodyOpacity) * t * t) * coverage;
        uint8_t *out = dst + (y * width + x) * 4;
        for (unsigned channel = 0; channel < 4; ++channel)
            out[channel] = (uint8_t)clamp(roundf(sample(src, u, v, channel) * alpha), 0, 255);
    }
    return true;
}
