# CLAUDE.md

PYNQ-Z2 上以部分重組（DFX）切換四種 3×3 濾鏡的專題。架構、目錄與建置步驟見 `README.md`。

## 驗證

改完濾鏡、`reference()` 或 `video_out.v` 後，執行 `bash .claude/skills/verify/verify.sh`。
它不涵蓋合成、時序與上板；這些只能在使用者的 Windows 電腦（Vivado / Vitis HLS 2020.2）和板子上做，沒跑過就明說。

## 不可破壞的限制

- **工具版本是 2020.2**：不要使用較新版本才有的 Tcl 指令或 HLS 語法。`fix_export.bat` 與 `run_hls.tcl` 的 Y2K22 修正要保留。
- **PCAP 時脈**：載入 overlay 後要降到 100 MHz，兩次重組至少間隔 0.2 秒。拿掉會偶發 Errno 110，只能斷電重開。
- **重組前先 decouple**：`decouple = 1` 時 RP 的握手訊號為 0，且 RP 保持在 reset。
- **濾鏡輸出格式**：影像位移 1 像素，前 2 列與前 2 行為 0，最後一個像素帶 TLAST，迴圈維持 II = 1。
- **同一算法有三份**：`filter_core.h`、`tb.cpp` 的 `ref_at()`、`dfx_filter.py` 的 `reference()` 必須一致。
- **四個濾鏡共用一個 RP**：top function 的介面與暫存器位址（0x00、0x10、0x18、0x20）必須相同；改動時要連同 `vivado/src/rm_*.v`、`filter_rp_bb.v` 與驅動一起改。

## 檔案

- `vivado/deploy/` 的 bitstream 是建置產物。改了 HLS 或 RTL 後它們就過期，要提醒使用者重建，不要手動編輯。
- `results/` 是板上實測數據，不要手改或用估計值取代。
- `vivado/src/rgb2dvi/` 是 Digilent 的第三方原始碼，保持不變。
- `.bat` 使用 CRLF，`.sh` 使用 LF。
