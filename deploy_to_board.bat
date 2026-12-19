@echo off
rem Copy bitstreams, driver and notebooks to the PYNQ-Z2 through its Samba share.
rem Board must be on and reachable (default http://192.168.2.99:9090).
set BOARD=192.168.2.99
cd /d "%~dp0"
echo Connecting to \\%BOARD%\xilinx ...
net use \\%BOARD%\xilinx xilinx /user:xilinx
if errorlevel 1 goto fail
xcopy /Y /I vivado\deploy\dfx\* \\%BOARD%\xilinx\dfx\
if errorlevel 1 goto fail
xcopy /Y /I vivado\deploy\full\* \\%BOARD%\xilinx\full\
if errorlevel 1 goto fail
xcopy /Y /I pynq\dfx_filter.py \\%BOARD%\xilinx\dfx\
if errorlevel 1 goto fail
xcopy /Y /I pynq\*.ipynb \\%BOARD%\xilinx\jupyter_notebooks\dfx_filter\
if errorlevel 1 goto fail
echo.
echo Done. Open http://%BOARD%:9090 , folder dfx_filter, run 01_verify_and_measure.ipynb
goto end
:fail
echo.
echo *** Copy FAILED. Check the cable / IP (ping %BOARD%). ***
:end
pause
