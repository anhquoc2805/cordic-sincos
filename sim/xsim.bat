@echo off
setlocal
rem Chay trong Vivado 2022.2 Command Prompt.
pushd "%~dp0.."
if not exist build\xsim mkdir build\xsim
cd build\xsim
call xvlog ..\..\rtl\cordic_core.v ..\..\rtl\cordic_ip_v1_0_S00_AXI.v ..\..\rtl\cordic_ip_v1_0.v ..\..\tb\tb_cordic_core.v ..\..\tb\tb_axi.v ..\..\tb\tb_sweep.v
if errorlevel 1 goto fail
for %%T in (tb_cordic_core tb_axi tb_sweep) do (
  call xelab %%T -debug typical -s %%T_sim
  if errorlevel 1 goto fail
  call xsim %%T_sim -runall -log %%T.log
  if errorlevel 1 goto fail
  findstr /C:"FAIL" %%T.log >nul && goto fail
  findstr /C:"PASS" %%T.log >nul || goto fail
)
where python >nul 2>nul || goto fail
python ..\..\verification\check.py rtl.csv > metrics.log
if errorlevel 1 goto fail
type metrics.log
popd
exit /b 0
:fail
echo Simulation failed. Check build\xsim.
popd
exit /b 1
