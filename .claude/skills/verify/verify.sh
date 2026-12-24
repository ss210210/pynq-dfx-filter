#!/usr/bin/env bash
# Logic checks that need neither Vivado nor the board.
# exit 0 = all passed, 1 = a check failed, 2 = none failed but some could not run
set -u
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failed=0
skipped=0

pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; sed 's/^/      /' "$2" | tail -n 20; failed=1; }
skip() { echo "SKIP  $1: $2"; skipped=1; }

# Xilinx's open-source ap_int headers, pinned and cached outside the repo
AP_URL=https://github.com/Xilinx/HLS_arbitrary_Precision_Types
AP_REV=200a9aecaadf471592558540dc5a88256cbf880f
ap=${XDG_CACHE_HOME:-$HOME/.cache}/pynq-dfx-filter/ap_types-$AP_REV
get_ap() {
    [ -f "$ap/include/ap_int.h" ] && return 0
    mkdir -p "$(dirname "$ap")" &&
    git init -q "$work/ap" &&
    git -C "$work/ap" fetch -q --depth 1 "$AP_URL" "$AP_REV" &&
    git -C "$work/ap" checkout -q FETCH_HEAD &&
    mv "$work/ap" "$ap"
}

# 1. each filter against the independent reference in tb.cpp
hls_ok=0
if ! command -v g++ >/dev/null; then
    skip "HLS filters" "g++ not found"
elif ! get_ap >"$work/ap.log" 2>&1; then
    skip "HLS filters" "could not download the ap_int headers"
else
    hls_ok=1
    for f in sobel gauss sharpen invert; do
        mkdir -p "$work/$f"
        if (cd "$work/$f" &&
            g++ -std=c++14 -w "-DFILTER_$(echo "$f" | tr a-z A-Z)" \
                -I"$here/shim" -I"$ap/include" -I"$root/hls/src" \
                "$root/hls/src/tb.cpp" "$root/hls/src/$f.cpp" -o tb &&
            ./tb) >"$work/$f.log" 2>&1
        then pass "HLS $f"
        else fail "HLS $f" "$work/$f.log"; hls_ok=0
        fi
    done
fi

# 2. the same output against reference() in the Python driver
py=
for p in python3 python; do
    if "$p" -c 'import numpy' >/dev/null 2>&1; then py=$p; break; fi
done
if [ "$hls_ok" = 0 ]; then
    skip "Python reference model" "needs the HLS checks to pass first"
elif [ -z "$py" ]; then
    skip "Python reference model" "Python with numpy not found"
elif "$py" "$here/check_reference.py" "$root" "$work" >"$work/py.log" 2>&1; then
    pass "Python reference model"
else
    fail "Python reference model" "$work/py.log"
fi

# 3. HDMI timing; the testbench always exits 0, so read its summary line
if ! command -v iverilog >/dev/null; then
    skip "HDMI video_out" "iverilog not found"
elif iverilog -g2012 -s tb -o "$work/video" "$root"/vivado/sim/*.v \
        "$root/vivado/src/video_out.v" >"$work/video.log" 2>&1 &&
     vvp -n "$work/video" >>"$work/video.log" 2>&1 &&
     grep -Eq 'good pixels=[1-9][0-9]* bad=0 ' "$work/video.log"
then pass "HDMI video_out"
else fail "HDMI video_out" "$work/video.log"
fi

echo "Not covered: synthesis, timing closure, partial reconfiguration, the board."
[ "$failed" = 1 ] && { echo "RESULT: FAILED"; exit 1; }
[ "$skipped" = 1 ] && { echo "RESULT: INCOMPLETE"; exit 2; }
echo "RESULT: PASSED"
