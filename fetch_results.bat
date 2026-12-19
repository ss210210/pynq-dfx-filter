@echo off
rem Copy measurement results from the board back to this PC (results\)
set BOARD=192.168.2.99
cd /d "%~dp0"
net use \\%BOARD%\xilinx xilinx /user:xilinx >nul 2>&1
xcopy /Y /I \\%BOARD%\xilinx\dfx\results\* results\
if errorlevel 1 (echo *** FAILED ***) else (echo Done.)
pause
