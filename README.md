# 基於部分重組之即時影像濾鏡動態切換系統（PYNQ-Z2）

彰化師範大學「可重組式晶片系統雛型設計與應用」期末專題  
組員：宋承祐 M1552007、林佩蓉 M1552030

四種 3×3 影像濾鏡（Sobel、高斯、銳化、反相）以 Vitis HLS 實作，共用同一塊可重組區（RP）。
執行中以部分重組（Dynamic Function eXchange, DFX）切換濾鏡，USB 攝影機即時 Demo 可用板上按鈕切換，
處理後的彩色影像由板上 HDMI OUT 以 1280×720 輸出。

| 量測項目（640×480 灰階） | 結果 |
| --- | --- |
| 四種濾鏡與軟體模型比對 | 逐像素一致 |
| FPGA 每張處理時間 | 12.1–14.5 ms |
| 部分重組（partial bitstream 1.25 MB） | 約 34 ms |
| 整顆 bitstream 重新載入（4.05 MB） | 1.14–1.25 s（加入 HDMI 後；先前版本 827–901 ms） |
| 連續切換壓力測試 | 180 / 180 成功 |

## 環境

- Windows 10，Vitis HLS 2020.2、Vivado 2020.2（安裝在 `C:\Xilinx`），並安裝 PYNQ-Z2 board files
- PYNQ-Z2，PYNQ 2.x 映像檔，IP 192.168.2.99，Jupyter `http://192.168.2.99:9090`
- USB 攝影機（接板子的 USB 埠）
- HDMI 螢幕（接板子的 HDMI OUT）

## 目錄

```
hls/            HLS 濾鏡
  src/            filter_core.h（共用 3x3 串流核心）、sobel/gauss/sharpen/invert.cpp、tb.cpp
  run_hls.bat     一鍵執行 csim、csynth、cosim、export（約 10–20 分鐘）
vivado/         DFX 建置
  src/            RP black box、四個 RM 包裝、decouple 電路、PYNQ-Z2 腳位約束
                  video_out.v（720p 時序＋跨時脈 FIFO）、hdmi_tx.vhd、rgb2dvi/（Digilent TMDS 編碼器）
  sim/            video_out 的模擬 testbench
  build_all.bat   一鍵執行：靜態設計 → 四個 RM 合成 → DFX 實作與 bitstream（約 30–60 分鐘）
  deploy/         已建好的 bitstream：dfx/（system.bit + 四個 partial）、full/（四顆完整 bitstream）
pynq/           板上程式
  dfx_filter.py   驅動：DfxFilter（部分重組）、FullSwitch（整顆 bitstream 備案）、HdmiOut（HDMI 輸出）、軟體參考模型
  01_verify_and_measure.ipynb    正確性、處理速度、重組時間
  02_camera_demo.ipynb           USB 攝影機即時 Demo，彩色輸出到 HDMI（BTN0–3 切換，LD0–3 顯示目前濾鏡）
  03_reconfig_stress_test.ipynb  三種情境各連續切換 60 次
results/        板上量測結果（CSV 與圖）
deploy_to_board.bat   經 Samba 把 bitstream、驅動、notebook 複製到板子
fetch_results.bat     把板上量測結果抓回 results/
```

## 建置與執行

1. **HLS**：雙擊 `hls\run_hls.bat`。四個濾鏡依序 C 模擬、合成、C/RTL co-simulation、匯出 IP，摘要寫在 `hls\results.txt`。
   Vitis HLS 2020.2 匯出時的 Y2K22 錯誤（bad lexical cast）由腳本自動修正。
2. **Vivado DFX**：雙擊 `vivado\build_all.bat`，log 在 `vivado\logs\`，結果在 `vivado\deploy\`。
   只想上板測試可跳過 1、2 兩步，直接使用 repo 內已建好的 `vivado\deploy\`。
   **注意**：目前 repo 內的 `vivado\deploy\` 仍是加入 HDMI 前的版本（沒有 `axi_vdma_0`），`02_camera_demo.ipynb` 需設 `DISPLAY = 'jupyter'`；
   要用 HDMI 輸出請先執行 `build_all.bat` 重新建置。
3. **部署**：板子開機並接上網路後，雙擊 `deploy_to_board.bat`。檔案會放到板上的
   `/home/xilinx/dfx/`、`/home/xilinx/full/` 與 `jupyter_notebooks/dfx_filter/`。
4. **驗證與量測**：在 Jupyter 執行 `01_verify_and_measure.ipynb`（可再跑 `03_reconfig_stress_test.ipynb`），
   之後雙擊 `fetch_results.bat` 把結果抓回 `results\`。
5. **Demo**：USB 攝影機與 HDMI 螢幕接上板子，執行 `02_camera_demo.ipynb`。BTN0–3 依序切換 Sobel、高斯、銳化、反相；
   把 `MODE` 改成 `'full'` 可改用整顆 bitstream 切換做對照。

## 設計重點

- **HLS**：line buffer（2 × 1920 bytes）＋ 3×3 視窗，II = 1；8-bit AXI4-Stream 輸入輸出，最後一個像素帶 TLAST；
  AXI4-Lite 暫存器 ap_ctrl 0x00、width 0x10、height 0x18、param 0x20。
- **Vivado**：RTL 包裝＋non-project DFX Tcl 流程（不使用 Block Design Container）。
  RP 為 `filter_rp_i`，pblock 取時脈區 X1Y2，`RESET_AFTER_RECONFIG`；decouple 以 Verilog 把 RP 與靜態區的握手訊號強制為 0。
  四組配置 WNS +0.900 ns，`pr_verify` 通過。
- **HDMI 彩色輸出**（靜態區）：block design 加入 `axi_vdma_0` 與像素時脈 `clk_wiz_pix`，
  VDMA 以 park mode 從 DDR 讀 1280×720、24-bit（OpenCV BGR 順序）雙緩衝影格，經 `video_out.v` 與 `rgb2dvi` 送到 HDMI OUT（720p60）。
  濾鏡本身仍是 8-bit 單通道，彩色模式由 `DfxFilter.run_color()` 對 B、G、R 三個通道各跑一次再合併。
- **位址**：濾鏡 0x43C00000、AXI DMA 0x40400000、axi_gpio_dec 0x41200000、axi_gpio_io 0x41210000。
- **部分重組**：`dfx_filter.py` 把 .bit 轉成 .bin，經 Linux `fpga_manager`（flags = 1）由 PCAP 載入。

## 已知問題：PCAP 時脈

PYNQ-Z2 開機時 PCAP 時脈為 200 MHz，連續部分重組會偶發
`Error after writing image data to FPGA`（Errno 110），之後連整顆 bitstream 都載不進去，只能斷電重開。
`dfx_filter.py` 載入 overlay 後會把 SLCR 的 PCAP_CLK_CTRL 改成 100 MHz，並讓兩次重組至少間隔 0.2 秒；
修正後 180 次連續切換全部成功，代價是重組時間由約 21 ms 增加到約 34 ms。

## 第三方原始碼

`vivado/src/rgb2dvi/` 取自 Digilent vivado-library（ip/rgb2dvi/src），© 2014 Digilent Inc.，BSD 3-clause 授權，未經修改。
