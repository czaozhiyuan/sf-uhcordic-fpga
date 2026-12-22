# Run Vivado 2020.2 xsim Bit-Exact Verification and SAIF Export
$ErrorActionPreference = "Stop"

$projRoot = "e:\Dev_kits\zynq_7020\sf_uhcordic_project"
$vivadoBin = "F:\Xilinx\Vivado\2020.2\bin"
$simWork = Join-Path $projRoot "results\sim_logs\xsim_work"
New-Item -ItemType Directory -Force -Path $simWork | Out-Null
Set-Location $simWork

$xvlog = Join-Path $vivadoBin "xvlog.bat"
$xelab = Join-Path $vivadoBin "xelab.bat"
$xsim  = Join-Path $vivadoBin "xsim.bat"

$rtlFiles = @(
    "$projRoot\rtl\range_reduction.v",
    "$projRoot\rtl\coarse_rom_16bit.v",
    "$projRoot\rtl\coarse_rom_24bit.v",
    "$projRoot\rtl\sf_uhcordic_core.v",
    "$projRoot\rtl\baseline_std_cordic.v",
    "$projRoot\rtl\baseline_pwl_lut.v",
    "$projRoot\tb\tb_sf_uhcordic.v"
)

Write-Host "=== [1/3] Compiling RTL & Testbench with xvlog ==="
& $xvlog --work work $rtlFiles
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "=== [2/3] Elaborating with xelab ==="
& $xelab -debug typical --timescale 1ns/1ps work.tb_sf_uhcordic -s tb_sim
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Create xsim Tcl script to run simulation and export SAIF for each DUT
$tclPath = Join-Path $simWork "run_saif.tcl"
@"
open_saif e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/sim_activity.saif
log_saif [get_objects -r /tb_sf_uhcordic/u_dut16/*]
log_saif [get_objects -r /tb_sf_uhcordic/u_dut24/*]
log_saif [get_objects -r /tb_sf_uhcordic/u_base_std/*]
log_saif [get_objects -r /tb_sf_uhcordic/u_base_pwl/*]
run all
close_saif
quit
"@ | Set-Content -Encoding ASCII $tclPath

Write-Host "=== [3/3] Running xsim & Exporting SAIF ==="
& $xsim tb_sim -tclbatch "run_saif.tcl" -log "e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/xsim_verify.log"
exit $LASTEXITCODE
