// tb.cpp - C simulation / co-simulation testbench for all four filters.
// Build with one of -DFILTER_SOBEL / -DFILTER_GAUSS / -DFILTER_SHARPEN / -DFILTER_INVERT.
// Compares the hardware function with an independent software reference
// and writes tb_in.pgm / tb_out.pgm / tb_ref.pgm for viewing.
#include <cstdio>
#include <cstdlib>
#include <vector>
#include "filter_core.h"

#if defined(FILTER_SOBEL)
#define TOP sobel_filter
#define NAME "sobel"
#define PARAM 0
#elif defined(FILTER_GAUSS)
#define TOP gauss_filter
#define NAME "gauss"
#define PARAM 0
#elif defined(FILTER_SHARPEN)
#define TOP sharpen_filter
#define NAME "sharpen"
#define PARAM 1
#elif defined(FILTER_INVERT)
#define TOP invert_filter
#define NAME "invert"
#define PARAM 0
#else
#error "define FILTER_SOBEL / FILTER_GAUSS / FILTER_SHARPEN / FILTER_INVERT"
#endif

void TOP(hls::stream<pix_t> &in, hls::stream<pix_t> &out, int width, int height, int param);

static const int W = 64, H = 48;

static int clampi(int x) { return x < 0 ? 0 : (x > 255 ? 255 : x); }

static int ref_at(const std::vector<int> &img, int r, int c, int param) {
    // r, c = centre pixel of the window
    auto P = [&](int dr, int dc) { return img[(r + dr) * W + (c + dc)]; };
#if defined(FILTER_SOBEL)
    int gx = (P(-1, 1) + 2 * P(0, 1) + P(1, 1)) - (P(-1, -1) + 2 * P(0, -1) + P(1, -1));
    int gy = (P(1, -1) + 2 * P(1, 0) + P(1, 1)) - (P(-1, -1) + 2 * P(-1, 0) + P(-1, 1));
    int m = abs(gx) + abs(gy);
    if (param > 0) return m > param ? 255 : 0;
    return clampi(m);
#elif defined(FILTER_GAUSS)
    int s = P(-1, -1) + 2 * P(-1, 0) + P(-1, 1) + 2 * P(0, -1) + 4 * P(0, 0) + 2 * P(0, 1)
          + P(1, -1) + 2 * P(1, 0) + P(1, 1);
    return (s + 8) >> 4;
#elif defined(FILTER_SHARPEN)
    int k = param <= 0 ? 1 : (param > 8 ? 8 : param);
    int c0 = P(0, 0);
    return clampi(c0 + k * (4 * c0 - P(-1, 0) - P(1, 0) - P(0, -1) - P(0, 1)));
#else
    return 255 - P(0, 0);
#endif
}

static void save_pgm(const char *fn, const std::vector<int> &img) {
    FILE *f = fopen(fn, "wb");
    if (!f) return;
    fprintf(f, "P5\n%d %d\n255\n", W, H);
    for (int v : img) fputc(v, f);
    fclose(f);
}

int main() {
    std::vector<int> img(W * H), hw(W * H), ref(W * H, 0);
    srand(1);
    for (int r = 0; r < H; r++)
        for (int c = 0; c < W; c++) {
            int v = (c * 4 + r * 2) & 0xff;               // gradient
            if (r > 16 && r < 32 && c > 20 && c < 44) v = 230; // bright box (edges)
            v = clampi(v + (rand() % 21) - 10);           // noise
            img[r * W + c] = v;
        }

    hls::stream<pix_t> in, out;
    for (int i = 0; i < W * H; i++) {
        pix_t p;
        p.data = img[i];
        p.keep = -1; p.strb = -1; p.user = (i == 0); p.id = 0; p.dest = 0;
        p.last = (i == W * H - 1);
        in.write(p);
    }

    TOP(in, out, W, H, PARAM);

    int errors = 0, last_errors = 0;
    for (int i = 0; i < W * H; i++) {
        pix_t q = out.read();
        hw[i] = (int)q.data;
        bool want_last = (i == W * H - 1);
        if ((bool)q.last != want_last) last_errors++;
    }
    // output (r,c) = window centred on input (r-1,c-1); border 0
    for (int r = 2; r < H; r++)
        for (int c = 2; c < W; c++)
            ref[r * W + c] = ref_at(img, r - 1, c - 1, PARAM);

    for (int i = 0; i < W * H; i++)
        if (hw[i] != ref[i]) {
            if (errors < 10)
                printf("mismatch at (%d,%d): hw=%d ref=%d\n", i / W, i % W, hw[i], ref[i]);
            errors++;
        }

    save_pgm("tb_in.pgm", img);
    save_pgm("tb_out.pgm", hw);
    save_pgm("tb_ref.pgm", ref);

    printf("[%s] %dx%d pixels, mismatches=%d, TLAST errors=%d, leftover=%d\n",
           NAME, W, H, errors, last_errors, (int)!in.empty());
    if (errors || last_errors || !in.empty()) {
        printf("TEST FAILED\n");
        return 1;
    }
    printf("TEST PASSED\n");
    return 0;
}
