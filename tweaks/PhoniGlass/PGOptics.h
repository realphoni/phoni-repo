#ifndef PG_OPTICS_H
#define PG_OPTICS_H
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct { const uint8_t *rgba; size_t length, width, height, stride; } PGTexture;
typedef struct {
    float width, height, radius, band, amount, opacity;
    // Panel points -> normalized coordinates in the actual wallpaper image.
    float a, b, c, d, tx, ty;
} PGOptics;

// Render only the refracting edge band; the interior stays transparent over native blur.
// Source and result are premultiplied RGBA. No allocation, UIKit, capture, or timers.
bool PGRenderRefraction(PGTexture source, uint8_t *result, size_t length,
                        size_t width, size_t height, PGOptics optics);
#endif
