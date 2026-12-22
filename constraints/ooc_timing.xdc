# Unified OOC Timing Constraint Template
# Clock period is overridden dynamically by scripts/vivado_impl.tcl
create_clock -period 5.000 -name clk [get_ports clk]
