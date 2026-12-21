@echo off
rem Double-click: builds static design, 4 reconfigurable modules, DFX bitstreams.
rem Takes roughly 30-60 minutes. Logs in vivado\logs\
cd /d "%~dp0"
if not exist logs mkdir logs
call C:\Xilinx\Vivado\2020.2\settings64.bat

rem keep the previous (no-HDMI) bitstreams once, in deploy_noHDMI\
if exist deploy\dfx\system.bit if not exist deploy_noHDMI\dfx\system.bit xcopy /E /I /Y deploy deploy_noHDMI >nul
rem keep the gray-HDMI bitstreams once, in deploy_grayHDMI\
if exist deploy\dfx\system.bit if not exist deploy_grayHDMI\dfx\system.bit xcopy /E /I /Y deploy deploy_grayHDMI >nul

echo [1/3] Static design (block design + synthesis) ...
call vivado -mode batch -nojournal -log logs\1_static.log -source build_static.tcl
if errorlevel 1 goto fail

echo [2/3] Reconfigurable modules (4 x synthesis) ...
call vivado -mode batch -nojournal -log logs\2_rm.log -source build_rm.tcl
if errorlevel 1 goto fail

echo [3/3] DFX implementation + bitstreams ...
call vivado -mode batch -nojournal -log logs\3_dfx.log -source build_dfx.tcl
if errorlevel 1 goto fail

echo.
echo ALL DONE. Bitstreams are in vivado\deploy\
type deploy\sizes.txt
goto end

:fail
echo.
echo *** A step FAILED. Check the log. ***

:end
pause
