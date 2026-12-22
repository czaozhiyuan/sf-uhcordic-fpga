# Run Unified 6-Config Matrix xsim Verification + High-Coverage SAIF Export
$ErrorActionPreference = "Stop"

$projRoot = "e:\Dev_kits\zynq_7020\sf_uhcordic_project"
$vivadoBin = "F:\Xilinx\Vivado\2020.2\bin"
$simWork = Join-Path $projRoot "results\sim_logs\xsim_matrix"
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
    "$projRoot\rtl\baseline_prescaled_cordic.v",
    "$projRoot\rtl\baseline_pwl_lut.v",
    "$projRoot\rtl\ooc_unified_wrapper.v",
    "$projRoot\tb\tb_matrix.v"
)

& $xvlog --work work $rtlFiles
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

& $xelab -debug typical --timescale 1ns/1ps work.tb_matrix -s tb_mat_sim
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$tclPath = Join-Path $simWork "run_mat_saif.tcl"
@"
open_saif e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/matrix_activity.saif
log_saif [get_objects -r /tb_matrix/u_mat_a/*]
log_saif [get_objects -r /tb_matrix/u_mat_bc/*]
log_saif [get_objects -r /tb_matrix/u_mat_d/*]
log_saif [get_objects -r /tb_matrix/u_mat_e/*]
log_saif [get_objects -r /tb_matrix/u_mat_f/*]
run all
close_saif
quit
"@ | Set-Content -Encoding ASCII $tclPath

& $xsim tb_mat_sim -tclbatch "run_mat_saif.tcl" -log "e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/xsim_matrix.log"
exit $LASTEXITCODE
