// filter_core.h - shared 3x3 streaming filter core (Vitis HLS 2020.2)
// Input/output: 8-bit grayscale AXI4-Stream, one pixel per beat.
// Output pixel (r,c) = kernel centred on input (r-1,c-1): image shifted 1 px,
// first 2 rows / 2 columns are 0. TLAST is set on the last pixel.
#ifndef FILTER_CORE_H
#define FILTER_CORE_H

#include <ap_int.h>
#include <hls_stream.h>
#include <ap_axi_sdata.h>

typedef ap_axiu<8, 1, 1, 1> pix_t;
typedef ap_uint<8> u8;

#define MAX_W 1920
#define MAX_H 1080

template <class K>
void filter3x3(hls::stream<pix_t> &in, hls::stream<pix_t> &out,
               int width, int height, int param) {
    static u8 lb[2][MAX_W];
#pragma HLS ARRAY_PARTITION variable=lb complete dim=1
    u8 win[3][3];
#pragma HLS ARRAY_PARTITION variable=win complete dim=0

    for (int i = 0; i < 3; i++)
        for (int j = 0; j < 3; j++)
            win[i][j] = 0;

row_loop:
    for (int r = 0; r < height; r++) {
#pragma HLS LOOP_TRIPCOUNT min=480 max=1080
    col_loop:
        for (int c = 0; c < width; c++) {
#pragma HLS LOOP_TRIPCOUNT min=640 max=1920
#pragma HLS PIPELINE II=1
            pix_t p = in.read();
            u8 v = p.data;
            u8 a = lb[0][c];
            u8 b = lb[1][c];
            lb[0][c] = b;
            lb[1][c] = v;

            for (int i = 0; i < 3; i++) {
                win[i][0] = win[i][1];
                win[i][1] = win[i][2];
            }
            win[0][2] = a;
            win[1][2] = b;
            win[2][2] = v;

            u8 o = (r >= 2 && c >= 2) ? K::apply(win, param) : u8(0);

            pix_t q;
            q.data = o;
            q.keep = -1;
            q.strb = -1;
            q.user = (r == 0 && c == 0) ? 1 : 0;
            q.id = 0;
            q.dest = 0;
            q.last = (r == height - 1 && c == width - 1) ? 1 : 0;
            out.write(q);
        }
    }
}

static inline u8 clamp255(int x) {
    return (x < 0) ? u8(0) : (x > 255) ? u8(255) : u8(x);
}

// ---- kernels ----
struct SobelK {
    // param = 0 : gradient magnitude |gx|+|gy| (clamped)
    // param > 0 : binary edge map, 255 if magnitude > param
    static u8 apply(u8 w[3][3], int param) {
#pragma HLS INLINE
        int gx = (w[0][2] + 2 * w[1][2] + w[2][2]) - (w[0][0] + 2 * w[1][0] + w[2][0]);
        int gy = (w[2][0] + 2 * w[2][1] + w[2][2]) - (w[0][0] + 2 * w[0][1] + w[0][2]);
        int ax = gx < 0 ? -gx : gx;
        int ay = gy < 0 ? -gy : gy;
        int m = ax + ay;
        if (param > 0) return (m > param) ? u8(255) : u8(0);
        return clamp255(m);
    }
};

struct GaussK {
    // 1 2 1 / 2 4 2 / 1 2 1, divided by 16 (rounded). param unused.
    static u8 apply(u8 w[3][3], int param) {
#pragma HLS INLINE
        int s = w[0][0] + 2 * w[0][1] + w[0][2]
              + 2 * w[1][0] + 4 * w[1][1] + 2 * w[1][2]
              + w[2][0] + 2 * w[2][1] + w[2][2];
        return u8((s + 8) >> 4);
    }
};

struct SharpenK {
    // out = c + k*(4c - up - down - left - right), k = param (0 -> 1)
    static u8 apply(u8 w[3][3], int param) {
#pragma HLS INLINE
        int k = (param <= 0) ? 1 : (param > 8 ? 8 : param);
        int c = w[1][1];
        int lap = 4 * c - w[0][1] - w[2][1] - w[1][0] - w[1][2];
        return clamp255(c + k * lap);
    }
};

struct InvertK {
    // 255 - centre pixel. param unused.
    static u8 apply(u8 w[3][3], int param) {
#pragma HLS INLINE
        return u8(255 - w[1][1]);
    }
};

#endif
