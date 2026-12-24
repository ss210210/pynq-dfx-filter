// Minimal stand-in for the Vitis HLS header, for g++ checks only.
// Models an unbounded FIFO: no timing, depth or back-pressure.
#ifndef VERIFY_HLS_STREAM_H
#define VERIFY_HLS_STREAM_H
#include <cstdio>
#include <cstdlib>
#include <deque>

namespace hls {
template <class T>
class stream {
    std::deque<T> q;
public:
    T read() {
        if (q.empty()) {
            fprintf(stderr, "read from an empty hls::stream\n");
            exit(1);
        }
        T v = q.front();
        q.pop_front();
        return v;
    }
    void write(const T &v) { q.push_back(v); }
    bool empty() const { return q.empty(); }
};
}
#endif
