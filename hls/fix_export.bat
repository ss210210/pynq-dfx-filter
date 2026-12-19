@echo off
rem Re-run IP packaging after the 2020.2 "Y2K22" export bug (revision number patched).
cd /d "%~dp0"
echo Packaging 4 IPs, about 2-4 minutes ...
for %%f in (sobel gauss sharpen invert) do (
  pushd prj_%%f\sol1\impl\ip
  call pack.bat > pack_fix.log 2>&1
  if exist component.xml (echo %%f_filter : IP OK) else (echo %%f_filter : IP FAILED)
  popd
)
echo.
echo Finished.
pause
