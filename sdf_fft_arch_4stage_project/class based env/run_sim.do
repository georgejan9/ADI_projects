# ==============================================================
# run_sim.do  —  QuestaSim / ModelSim compile & run script
#
# Usage:
#   cd <project>/class based env
#   vsim -do run_sim.do
#
# Or with plusarg overrides:
#   vsim -do run_sim.do +NUM_FRAMES=10
# ==============================================================

# Create work library if it does not exist
if [file exists work] {
    vdel -lib work -all
}
vlib work

# ---- Compile order ----

# 1. Interface
vlog -sv -timescale "1ns/1ps" fft_interface.sv

# 2. Package (includes all class components: stimulus, driver, monitor, scoreboard, env)
vlog -sv -timescale "1ns/1ps" fft_pkg.sv

# 3. RTL modules (order: leaf -> top)
vlog -sv -timescale "1ns/1ps" ../RTL/fixed_round_sat.sv
vlog -sv -timescale "1ns/1ps" ../RTL/generic_butterfly.sv
vlog -sv -timescale "1ns/1ps" ../RTL/generic_cmult.sv
vlog -sv -timescale "1ns/1ps" ../RTL/twiddle_rom.sv
vlog -sv -timescale "1ns/1ps" ../RTL/sdf_stage_ctrl.sv
vlog -sv -timescale "1ns/1ps" ../RTL/sdf_stage.sv
vlog -sv -timescale "1ns/1ps" ../RTL/sdf_fft_top.sv

# 4. Top-level testbench
vlog -sv -timescale "1ns/1ps" fft_tb_top.sv

# ---- Simulate ----
vsim -c -t 1ps fft_tb_top {+STIM_FILE=../matlab files/sdf_fft16_fixed_io.txt} -do "run -all; quit -f"
