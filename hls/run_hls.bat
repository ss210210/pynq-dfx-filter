@echo off
rem Double-click to run all HLS steps. Log: hls\hls_run.log, summary: hls\results.txt
cd /d "%~dp0"
call C:\Xilinx\Vitis_HLS\2020.2\settings64.bat
echo Running Vitis HLS (csim / synth / cosim / export) for 4 filters ...
echo This takes about 10-20 minutes. Do not close this window.
call vitis_hls -f run_hls.tcl > hls_run.log 2>&1
echo.
echo ===== results =====
type results.txt
echo.
echo Finished.
pause
