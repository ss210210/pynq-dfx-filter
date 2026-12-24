---
name: verify
description: 不需要 Vivado 或 PYNQ-Z2 板子，驗證四個 HLS 濾鏡、Python 參考模型與 HDMI 時序。修改 hls/src、pynq/dfx_filter.py 的 reference()、vivado/src/video_out.v 或 vivado/sim 之後使用，或使用者要求驗證時使用。
---

# 驗證

在 repo 根目錄執行：

```bash
bash .claude/skills/verify/verify.sh
```

需要 `g++`、`iverilog`、Python 與 numpy。第一次執行會從 GitHub 下載 Xilinx 的 ap_int 標頭檔。
在雲端 Linux 缺工具時，用 `apt-get install -y g++ iverilog python3-numpy` 安裝後重跑。
在使用者的 Windows 電腦上，需要 WSL 或裝有這些工具的 Git Bash；安裝前先問使用者。

## 判讀

| 結束碼 | 意思 | 下一步 |
| --- | --- | --- |
| 0 | 全部通過 | 回報結果與下面未涵蓋的項目 |
| 1 | 有檢查失敗 | 看輸出找原因，修好後重跑 |
| 2 | 有檢查沒跑到 | 補上工具後重跑；補不了就說明哪一項沒驗證 |

失敗時修正設計本身。不要為了通過而放寬 testbench 或參考模型；若認為是它們寫錯，先說明理由。
有意改變濾鏡算法時，`filter_core.h`、`tb.cpp` 的 `ref_at()`、`dfx_filter.py` 的 `reference()` 要一起改。

## 未涵蓋

這裡用簡化的 `hls::stream`，只驗證運算結果，不等於 Vitis 的 cosim。以下要由使用者在自己的電腦或板子上執行，不要說成已驗證：

- 合成與 cosim：`hls\run_hls.bat`（約 10–20 分鐘）
- 時序收斂、`pr_verify`、bitstream：`vivado\build_all.bat`（約 30–60 分鐘）
- 部分重組與實機：`01_verify_and_measure.ipynb`、`03_reconfig_stress_test.ipynb`
