// sharpen.cpp - top function sharpen_filter (one reconfigurable module of RP "filter")
#include "filter_core.h"

void sharpen_filter(hls::stream<pix_t> &in, hls::stream<pix_t> &out,
                 int width, int height, int param) {
#pragma HLS INTERFACE axis port=in
#pragma HLS INTERFACE axis port=out
#pragma HLS INTERFACE s_axilite port=width bundle=ctrl
#pragma HLS INTERFACE s_axilite port=height bundle=ctrl
#pragma HLS INTERFACE s_axilite port=param bundle=ctrl
#pragma HLS INTERFACE s_axilite port=return bundle=ctrl
    filter3x3<SharpenK>(in, out, width, height, param);
}
