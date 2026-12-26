# Run Exhaustive 91,271-Code Real-RTL Verification in Vivado 2020.2 xsim
$ErrorActionPreference = "Stop"

$projRoot  = "e:\Dev_kits\zynq_7020\sf_uhcordic_project"
$vivadoBin = "F:\Xilinx\Vivado\2020.2\bin"
$simWork   = Join-Path $projRoot "results\sim_logs\xsim_exh"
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
    "$projRoot\tb\tb_exhaustive_rtl.v"
)

& $xvlog --work work $rtlFiles
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

& $xelab --timescale 1ns/1ps work.tb_exhaustive_rtl -s tb_exh_sim
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

& $xsim tb_exh_sim -runall -log "e:/Dev_kits/zynq_7020/sf_uhcordic_project/results/sim_logs/xsim_exhaustive_91271.log"
exit $LASTEXITCODE
