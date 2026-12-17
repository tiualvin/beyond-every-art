#include "Pigment.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

// 64 px * 4 bytes keeps horizontal runs aligned for Metal blits.
// Keep the CPU's dirty set until a frame has actually been encoded.
enum { tileSize = 64, rowBytes = tileSize * 4, tileBytes = tileSize * rowBytes };

struct DPPaint {
    int width, height, scale, columns, tiles;
    uint8_t *labels, *paint, *base, *coverage, *touched, *dirty;
    uint64_t inkRevision;
    bool wrote;
    DPStyle style;
    uint8_t pigment[3];
};

struct DPPatch {
    int width, height, count;
    struct { int index; uint8_t bytes[tileBytes]; } tiles[];
};

static const uint8_t paper[] = {253, 249, 240};
static inline int lesser(int a, int b) { return a < b ? a : b; }
static inline int greater(int a, int b) { return a > b ? a : b; }
static inline float unit(float x) { return x < 0 ? 0 : (x > 1 ? 1 : x); }
static inline uint8_t byte(float x) { return (uint8_t)(255 * unit(x) + 0.5f); }

DPPaint *dpCreate(int width, int height, int scale, const uint8_t *labels) {
    if (!labels || width <= 0 || height <= 0 || width > 4096 || height > 4096 ||
        scale <= 0 || scale > 8) return NULL;
    DPPaint *s = calloc(1, sizeof(*s));
    if (!s) return NULL;
    s->width = width;
    s->height = height;
    s->scale = scale;
    s->columns = (width + tileSize - 1) / tileSize;
    s->tiles = s->columns * ((height + tileSize - 1) / tileSize);
    size_t n = (size_t)width * height;
    s->labels = malloc(n);
    s->paint = calloc(n, 4);
    s->base = malloc(n * 4);
    s->coverage = malloc(n);
    s->touched = calloc(s->tiles, 1);
    s->dirty = malloc(s->tiles);
    if (!s->labels || !s->paint || !s->base || !s->coverage || !s->touched || !s->dirty) {
        dpDestroy(s);
        return NULL;
    }
    memcpy(s->labels, labels, n);
    dpInvalidate(s);
    return s;
}

void dpDestroy(DPPaint *s) {
    if (!s) return;
    free(s->labels);
    free(s->paint);
    free(s->base);
    free(s->coverage);
    free(s->touched);
    free(s->dirty);
    free(s);
}

const uint8_t *dpPixels(const DPPaint *s) { return s->paint; }
uint64_t dpInkRevision(const DPPaint *s) { return s->inkRevision; }

static DPRect bounds(const DPPaint *s, int tile) {
    int x = tile % s->columns * tileSize, y = tile / s->columns * tileSize;
    return (DPRect){ x, y, lesser(tileSize, s->width - x), lesser(tileSize, s->height - y) };
}

int dpMaxRegions(const DPPaint *s) { return s->tiles; }

int dpDirtyRegions(const DPPaint *s, DPRect *out) {
    int count = 0;
    for (int i = 0; i < s->tiles; ++i) {
        if (!s->dirty[i]) continue;
        DPRect r = bounds(s, i);
        if (count && out[count - 1].y == r.y && out[count - 1].x + out[count - 1].width == r.x)
            out[count - 1].width += r.width;
        else
            out[count++] = r;
    }
    return count;
}

void dpMarkClean(DPPaint *s) { memset(s->dirty, 0, s->tiles); }
void dpInvalidate(DPPaint *s) { memset(s->dirty, 1, s->tiles); }

void dpBegin(DPPaint *s, DPStyle style) {
    s->style = style;
    for (int i = 0; i < 3; i++)
        s->pigment[i] = style.erase ? paper[i] : (uint8_t)(style.rgb >> (16 - 8 * i));
}

// Snapshot a tile only on its first changed pixel. A stroke may cross itself
// hundreds of times. Every sample still blends against the same original.
static void touch(DPPaint *s, int tile) {
    DPRect r = bounds(s, tile);
    for (int y = r.y; y < r.y + r.height; ++y) {
        size_t p = (size_t)y * s->width + r.x;
        memcpy(s->base + 4 * p, s->paint + 4 * p, 4 * r.width);
        memset(s->coverage + p, 0, r.width);
    }
    s->touched[tile] = 1;
}

static float grain(int x, int y, int scale, bool pencil) {
    // Stable paper-space tooth. Graphite fibers are longer than chalk flecks.
    uint32_t u = (uint32_t)((x + 0.5f) * (pencil ? 1.5f : 1.7f) / scale);
    uint32_t v = (uint32_t)((y + 0.5f) * (pencil ? 3.8f : 1.7f) / scale);
    uint32_t h = u * 0x8da6b343u ^ v * 0xd8163841u;
    h ^= h >> 16;
    h *= 0x7feb352du;
    h ^= h >> 15;
    float fleck = (h & 0xffffu) / 65535.f;
    return unit(1 - fleck * fleck * (pencil ? 1.6f : 1.18f));
}

static inline uint8_t mixByte(int old, int value, int a) {
    return (uint8_t)((old * (255 - a) + value * a + 127) / 255);
}

static inline void apply(DPPaint *s, int tile, size_t p, uint8_t coverage, bool maximum) {
    if (!coverage) return;
    if (!s->touched[tile]) touch(s, tile);
    if (coverage <= s->coverage[p]) return;
    // Paper grain and opacity are constant within a stroke. The fully
    // covered center can never get darker, even for a translucent nib.
    s->coverage[p] = maximum ? 255 : coverage;
    uint8_t *dst = s->paint + p * 4;
    const uint8_t *src = s->base + p * 4;
    uint8_t next[4];
    for (int i = 0; i < 3; ++i) next[i] = mixByte(src[i], s->pigment[i], coverage);
    next[3] = mixByte(src[3], 255, coverage);
    if (!memcmp(dst, next, sizeof next)) return;
    memcpy(dst, next, sizeof next);
    // Coverage grows monotonically against a fixed base and pigment. Once a
    // byte differs it cannot return to the base during this stroke.
    s->touched[tile] = 2;
    s->dirty[tile] = 1;
    s->wrote = true;
}

#if defined(__clang__) && __has_builtin(__builtin_elementwise_sqrt) && !defined(DP_SCALAR_ONLY)
#define DP_VECTOR_WASH 1
typedef float DPFloat4 __attribute__((ext_vector_type(4)));
typedef uint8_t DPByte4 __attribute__((ext_vector_type(4)));

// Four neighboring Wash texels share the same nib, row and style. Keep
// the scalar calculation's projection, feather and byte rounding order.
static inline DPByte4 washCoverage(int x, float ax, float py, float r, float dr,
                                   float dx, float dy, float length2, float opacity) {
    DPFloat4 u = (DPFloat4){0.5f, 1.5f, 2.5f, 3.5f} + (float)x - ax;
    DPFloat4 v = py;
    DPFloat4 dot = u * dx + v * dy;
    DPFloat4 denominator = r * length2 + dr * dot;
    DPFloat4 numerator = r * dot + dr * (u * u + v * v);
    DPFloat4 one = 1.f, zero = 0.f;
    DPFloat4 safe = denominator > zero ? denominator : one;
    DPFloat4 t = numerator >= denominator ? one : (numerator > zero ? numerator / safe : zero);
    t = denominator > zero ? t : (dr > 0 ? one : zero);
    DPFloat4 ex = u - t * dx, ey = v - t * dy, radius = r + t * dr;
    DPFloat4 feather = radius * 0.6f;
    DPFloat4 minimum = 0.6f;
    feather = feather < minimum ? minimum : feather;
    DPFloat4 d2 = ex * ex + ey * ey;
    DPFloat4 alpha = 0.5f + (radius - __builtin_elementwise_sqrt(d2)) / (2 * feather);
    alpha = alpha < zero ? zero : (alpha > one ? one : alpha);
    alpha = alpha * alpha * (3 - 2 * alpha);
    return __builtin_convertvector(255 * (alpha * opacity) + 0.5f, DPByte4);
}
#else
#define DP_VECTOR_WASH 0
#endif

void dpSweep(DPPaint *s, DPTip a, DPTip b) {
    s->wrote = false;
    float scale = (float)s->scale;
    float ax = a.x * scale, ay = a.y * scale;
    float bx = b.x * scale, by = b.y * scale;
    float r = a.radius * scale, dr = b.radius * scale - r;
    bool marker = s->style.nib == DPMarker;
    bool graphite = s->style.nib == DPPencil, chalk = s->style.nib == DPPastel;
    float softness = s->style.nib == DPWash ? 0.6f : (chalk ? 0.16f : 0);
    float pad = (1 + softness) * fmaxf(r, r + dr) + 1;
    int top = greater(0, (int)floorf(fminf(ay, by) - pad));
    int bottom = lesser(s->height, (int)ceilf(fmaxf(ay, by) + pad));
    // Inverse transform of the -36 degree marker with a 0.42 minor axis.
    float c = marker ? 0.809016994f : 1, sn = marker ? -0.587785252f : 0;
    float sy = marker ? 1.f / 0.42f : 1;
    float dx = (bx - ax) * c + (by - ay) * sn;
    float dy = ((by - ay) * c - (bx - ax) * sn) * sy;
    float length2 = dx * dx + dy * dy;
    for (int y = top; y < bottom; ++y) {
        // Limit work on a fast diagonal slash to its narrow swept band.
        float lo = 0, hi = 1, py = y + 0.5f - ay;
        if (fabsf(by - ay) > 0.001f) {
            float first = (py - pad) / (by - ay), last = (py + pad) / (by - ay);
            lo = unit(fminf(first, last));
            hi = unit(fmaxf(first, last));
        }
        float x0 = ax + lo * (bx - ax), x1 = ax + hi * (bx - ax);
        int left = greater(0, (int)floorf(fminf(x0, x1) - pad));
        int right = lesser(s->width, (int)ceilf(fmaxf(x0, x1) + pad));
        int x = left;
#if DP_VECTOR_WASH
        // Clipped strokes reject most texels cheaply in the scalar path.
        if (s->style.nib == DPWash && !s->style.region) {
            for (; x + 4 <= right; x += 4) {
                size_t p = (size_t)y * s->width + x;
                DPByte4 samples = washCoverage(x, ax, py, r, dr, dx, dy, length2, s->style.opacity);
                // Only a snapshotted tile has initialized coverage. Never
                // read across the boundary into an untouched neighbor.
                int first = y / tileSize * s->columns + x / tileSize;
                if (x % tileSize <= tileSize - 4 && s->touched[first]) {
                    DPByte4 existing;
                    memcpy(&existing, s->coverage + p, sizeof existing);
                    DPByte4 changed = __builtin_convertvector(samples > existing, DPByte4);
                    uint32_t bits;
                    memcpy(&bits, &changed, sizeof bits);
                    if (!bits) continue;
                }
                for (int lane = 0; lane < 4; ++lane) {
                    if (!s->labels[p + lane] || !samples[lane]) continue;
                    int tile = y / tileSize * s->columns + (x + lane) / tileSize;
                    apply(s, tile, p + lane, samples[lane], false);
                }
            }
        }
#endif
        for (; x < right; ++x) {
            size_t p = (size_t)y * s->width + x;
            uint8_t label = s->labels[p];
            if (!label || (s->style.region && label != s->style.region)) continue;
            int tile = y / tileSize * s->columns + x / tileSize;
            if (s->style.nib != DPWash && s->touched[tile] && s->coverage[p] == 255) continue;
            float px = x + 0.5f - ax;
            float u = px, v = py;
            if (marker) { u = px * c + py * sn; v = (py * c - px * sn) * sy; }
            // Minimize distance / radius along the segment. A continuous
            // sweep prevents gaps even when the OS coalesces widely spaced tips.
            float dot = u * dx + v * dy;
            float denominator = r * length2 + dr * dot;
            // Most texels project onto an endpoint of the short sweep.
            // Divide only when the closest point lies inside the segment.
            float numerator = r * dot + dr * (u * u + v * v);
            float ex = u, ey = v, radius = r;
            if (denominator > 0 ? numerator >= denominator : dr > 0) {
                ex -= dx;
                ey -= dy;
                radius += dr;
            } else if (denominator > 0 && numerator > 0) {
                float t = numerator / denominator;
                ex -= t * dx;
                ey -= t * dy;
                radius += t * dr;
            }
            float feather = fmaxf(marker ? 1.f : 0.6f, radius * softness);
            float d2 = ex * ex + ey * ey;
            if (d2 >= (radius + feather) * (radius + feather)) continue;
            float alpha = unit(0.5f + (radius - sqrtf(d2)) / (2 * feather));
            alpha = alpha * alpha * (3 - 2 * alpha);
            bool maximum = alpha == 1;
            if (chalk || graphite) alpha *= grain(x, y, s->scale, graphite);
            apply(s, tile, p, byte(alpha * s->style.opacity), maximum);
        }
    }
    if (s->wrote) s->inkRevision++;
}

void dpCancel(DPPaint *s) {
    for (int tile = 0; tile < s->tiles; ++tile) {
        if (s->touched[tile] < 2) {
            s->touched[tile] = 0;
            continue;
        }
        DPRect r = bounds(s, tile);
        for (int y = r.y; y < r.y + r.height; ++y) {
            size_t p = 4 * ((size_t)y * s->width + r.x);
            memcpy(s->paint + p, s->base + p, 4 * r.width);
        }
        s->dirty[tile] = 1;
        s->touched[tile] = 0;
    }
}

DPPatch *dpFinish(DPPaint *s) {
    int count = 0;
    for (int i = 0; i < s->tiles; ++i) count += s->touched[i] == 2;
    DPPatch *patch = malloc(sizeof(DPPatch) + count * sizeof(patch->tiles[0]));
    if (patch) {
        patch->width = s->width;
        patch->height = s->height;
        patch->count = count;
        int slot = 0;
        for (int i = 0; i < s->tiles; ++i) {
            if (s->touched[i] != 2) continue;
            DPRect r = bounds(s, i);
            patch->tiles[slot].index = i;
            for (int y = 0; y < r.height; ++y) {
                size_t p = 4 * ((size_t)(r.y + y) * s->width + r.x);
                memcpy(patch->tiles[slot].bytes + rowBytes * y, s->base + p, 4 * r.width);
            }
            slot++;
        }
    }
    dpCommitWithoutPatch(s);
    return patch;
}

void dpCommitWithoutPatch(DPPaint *s) {
    memset(s->touched, 0, s->tiles);
}

void dpDestroyPatch(DPPatch *patch) { free(patch); }
size_t dpPatchCost(const DPPatch *p) { return sizeof(*p) + p->count * sizeof(p->tiles[0]); }

bool dpCopyBefore(uint8_t *destination, size_t count, const DPPatch *patch) {
    if (!destination || !patch || count != (size_t)patch->width * patch->height * 4) return false;
    int columns = (patch->width + tileSize - 1) / tileSize;
    for (int i = 0; i < patch->count; ++i) {
        int x = patch->tiles[i].index % columns * tileSize;
        int y = patch->tiles[i].index / columns * tileSize;
        int rows = lesser(tileSize, patch->height - y);
        int bytes = lesser(tileSize, patch->width - x) * 4;
        for (int j = 0; j < rows; ++j) {
            size_t p = 4 * ((size_t)(y + j) * patch->width + x);
            memcpy(destination + p, patch->tiles[i].bytes + j * rowBytes, bytes);
        }
    }
    return true;
}

bool dpRestorePixels(DPPaint *s, const uint8_t *pixels, size_t count) {
    if (!pixels || count != (size_t)s->width * s->height * 4) return false;
    memcpy(s->paint, pixels, count);
    dpInvalidate(s);
    return true;
}

uint64_t dpChecksum(const uint8_t *data, size_t count) {
    uint64_t hash = UINT64_C(14695981039346656037);
    for (size_t i = 0; i < count; ++i)
        hash = (hash ^ data[i]) * UINT64_C(1099511628211);
    return hash;
}

// An undo patch becomes its own redo patch after a swap.
void dpSwap(DPPaint *s, DPPatch *patch) {
    if (patch->width != s->width || patch->height != s->height) return;
    for (int i = 0; i < patch->count; ++i) {
        int tile = patch->tiles[i].index;
        DPRect r = bounds(s, tile);
        for (int y = 0; y < r.height; ++y) {
            uint8_t *a = s->paint + 4 * ((size_t)(r.y + y) * s->width + r.x);
            uint8_t *b = patch->tiles[i].bytes + rowBytes * y;
            uint8_t scratch[rowBytes];
            memcpy(scratch, a, 4 * r.width);
            memcpy(a, b, 4 * r.width);
            memcpy(b, scratch, 4 * r.width);
        }
        s->dirty[tile] = 1;
    }
}

void dpPreparePrint(uint8_t *rgba, const uint8_t *guide, size_t count) {
    for (size_t i = 0; i < count; ++i, rgba += 4) {
        if (!guide[i]) {
            memcpy(rgba, paper, 3);
            rgba[3] = 0;
        } else {
            // The original inkMatrix from apps/dapple/src/ink.ts.
            rgba[3] = byte(1.69f - (1.9f * rgba[0] + 1.15f * (rgba[1] + rgba[2])) / 255);
        }
    }
}

// Portable reference compositor, also used for thumbnails and non-Metal hosts.
void dpComposite(uint8_t *out, const uint8_t *print, const uint8_t *paint,
                 size_t count, bool starter, bool lineDrawing) {
    const uint8_t ink[] = {51, 26, 23};
    for (size_t i = 0; i < count; ++i, out += 4, paint += 4, print += 4) {
        for (int c = 0; c < 3; ++c) {
            int base = starter && !lineDrawing ? print[c] : paper[c];
            int color = lesser(255, paint[c] + (base * (255 - paint[3]) + 127) / 255);
            out[c] = lineDrawing
                ? (uint8_t)lesser(255, print[c] + (color * (255 - print[3]) + 127) / 255)
                : mixByte(color, lesser(color, ink[c]), print[3]);
        }
        out[3] = 255;
    }
}
