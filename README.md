# ADI Digital Design & Verification Projects

A collection of digital design, verification, FPGA, and DSP projects completed as part of an Analog Devices (ADI) digital/system design assignment. The work spans RTL design (SystemVerilog/Verilog), bus protocols (AHB-Lite, SPI), constrained-random and Python-based verification, FPGA and Zynq SoC implementation, a fixed-point FFT architecture, and a MATLAB communication-link model.

---

## Table of Contents

- [Projects at a Glance](#projects-at-a-glance)
- [Repository Structure](#repository-structure)
- [1. Verification Plan and ALU Test Environment](#1-verification-plan-and-alu-test-environment)
- [2. Cocotb ALU Testbench](#2-cocotb-alu-testbench)
- [3. AHB-Lite Master](#3-ahb-lite-master)
- [4. SPI Slave Controller](#4-spi-slave-controller)
- [5. FPGA Clock Divider and Counter](#5-fpga-clock-divider-and-counter)
- [6. Zynq HW/SW Co-Design (NAND)](#6-zynq-hwsw-co-design-nand)
- [7. SDF FFT-16 Architecture](#7-sdf-fft-16-architecture)
- [8. 64-QAM Baseband Communication Link](#8-64-qam-baseband-communication-link)
- [Tools and Requirements](#tools-and-requirements)
- [Notes on Large Files](#notes-on-large-files)
- [Author](#author)

---

## Projects at a Glance

| # | Project | Domain | Language / Tools |
|---|---|---|---|
| 1 | ALU verification plan + class-based test environment | Verification | SystemVerilog, QuestaSim/ModelSim |
| 2 | ALU cocotb testbench | Verification | Python, cocotb, Icarus Verilog |
| 3 | AHB-Lite master | Bus protocol / RTL | SystemVerilog |
| 4 | SPI slave + register map | Serial protocol / RTL | SystemVerilog |
| 5 | FPGA clock divider and 3-bit counter | FPGA | Verilog, Vivado |
| 6 | Zynq hardware/software NAND | SoC co-design | Verilog, C, Vivado, Xilinx SDK |
| 7 | 4-stage radix-2 SDF FFT-16 | DSP architecture | MATLAB, SystemVerilog |
| 8 | 64-QAM baseband link with equalizers | Communications / DSP | MATLAB |

---

## Repository Structure

```
ADI_project/
├── Verification_plan/                    # ALU verification plan (.md + .pdf)
├── Test_Enviroment/                      # Class-based SV testbench + coverage for the ALU
├── Cocotb/                               # Python (cocotb) testbench for the same ALU
├── AHB/                                  # AHB-Lite master, slave model, testbench, report
├── SPI_project/                          # SPI slave, register map, testbench, report
├── FPGA_project/                         # Vivado clock divider / counter project
├── HW_SW_NAND_Project/                   # Zynq-7000 (ZedBoard) HW/SW NAND project
├── sdf_fft_arch_4stage_project/          # SDF FFT-16: MATLAB model, RTL, UVM-style env
└── 64-QAM Baseband Communication Link Project/   # MATLAB link simulation
```

---

## 1. Verification Plan and ALU Test Environment

**Folders:** `Verification_plan/`, `Test_Enviroment/`

A full verification flow for a parameterized ALU (default 16-bit signed operands, 17-bit output, registered outputs, asynchronous active-low reset).

| `sel` | Operation | `Arith` | `Logic` |
|---|---|---|---|
| `00` | A + B | 1 | 0 |
| `01` | A - B | 1 | 0 |
| `10` | A & B (MSB = 0) | 0 | 1 |
| `11` | A \| B (MSB = 0) | 0 | 1 |

**Verification plan** (`Verification plan .md`, `Verification_Plan_for_ALU.pdf`) defines the checker rules (reset behavior, one-cycle output latency, MSB checks, `Arith ^ Logic == 1`) and the functional coverage goals.

**Class-based testbench** (`Test_Enviroment/`) includes:
- `transaction`, `generator`, `driver`, `monitor`, `agent`, `scoreboard`, `env`, and `tb_top`
- `alu_interface.sv` with clocking blocks and modports to avoid races
- Mid-operation asynchronous reset injection
- Self-checking scoreboard with a golden reference model
- `coverage.sv`: opcode coverage, all 12 `sel` transitions, `Arith`/`Logic` toggles, operand corner values (0, max positive, max negative, -1), MSB coverage, reset coverage, and `cross_A_B_sel`

Full write-up: `ALU_Verification_Enviroment_Report.pdf` and `Test Enviroment.md`.

**Run (QuestaSim/ModelSim):**
```bash
cd Test_Enviroment
vlog -sv ALU.sv alu_interface.sv tb_top.sv
vsim -coverage work.tb_top -do "run -all"
```
> Adjust the compile list if your simulator needs a specific package/file order.

---

## 2. Cocotb ALU Testbench

**Folder:** `Cocotb/`

A Python verification environment for the same ALU, using [cocotb](https://www.cocotb.org/) with Icarus Verilog. Tests in `tb_alu.py`:

- `test_alu_reset`
- `test_alu_addition`
- `test_alu_subtraction`
- `test_alu_and`
- `test_alu_or`
- `test_alu_sel_toggling`
- `test_alu_corner_cases`
- `test_alu_random_mixed`

`run_tests.py` builds the design and runs the suite.

```bash
pip install cocotb
# Icarus Verilog must be installed and on your PATH
cd Cocotb
python run_tests.py
```

> `run_tests.py` looks for `ALU.sv` in the same folder as the script, so copy `Test_Enviroment/ALU.sv` into `Cocotb/` before running.

---

## 3. AHB-Lite Master

**Folder:** `AHB/`

An AMBA 3 AHB-Lite master (ARM IHI 0033A) with a simple user command interface.

- Parameterized address and data width (default 32 bits)
- Byte, halfword and word transfers
- Burst types: SINGLE, INCR, WRAP4, INCR4, WRAP8, INCR8, WRAP16, INCR16
- Locked sequence support, wait-state handling (`HREADY`), and `HRESP` error handling
- User-side handshake: `req_start`, `tx_ready`, `rx_valid`, `busy`, `done`, `error`

Files: `ahb_master.sv`, `ahb_slave_model.sv`, `ahb_master_tb.sv`, `AHB_Master_Design_Report.pdf`.

**Testbench scenarios:** single transfers (word/halfword/byte), fixed-length incrementing bursts (INCR4, INCR8), wrapping bursts (WRAP4), wait-state transfers (`HREADY = 0`), and slave ERROR response with recovery. The testbench prints a pass/fail summary.

```bash
cd AHB
vlog -sv ahb_master.sv ahb_slave_model.sv ahb_master_tb.sv
vsim -c work.ahb_master_tb -do "run -all; quit"
```

---

## 4. SPI Slave Controller

**Folder:** `SPI_project/`

A 4-wire SPI slave (`CSB`, `SCLK`, `SDI`, `SDO`) connected to a register map.

- 16-bit header: 1-bit R/W + 15-bit address
- 8-bit single and burst read/write with address auto-increment
- Combinational read path with a half-SCLK-cycle turnaround
- `sdo_oe` output-enable for tri-state control
- `register_map`: 32,768 x 8-bit memory, written on the falling SCLK edge

Files: `spi_slave.sv`, `register_map.sv`, `spi_slave_top.sv`, `tb_spi_slave.sv`, `spi_slave_frame.html` (frame-format visualization), `SPI_Slave_Design_Verification_Report.pdf`.

**Testbench scenarios:**
1. Single-byte write and read
2. Multi-byte burst write and read (auto-increment)
3. Address boundary rollover (`0x7FFF` to `0x0000`)
4. Variable CSB lead/lag timing margins
5. Aborted frame recovery (early CSB de-assertion)
6. Randomized stress test of 50 transactions

```bash
cd SPI_project
vlog -sv register_map.sv spi_slave.sv spi_slave_top.sv tb_spi_slave.sv
vsim -c work.tb_spi_slave -do "run -all; quit"
```

---

## 5. FPGA Clock Divider and Counter

**Folder:** `FPGA_project/`

A Vivado project that converts a 100 MHz board clock into a 1 Hz heartbeat and uses it to drive a free-running 3-bit LED counter.

```
100 MHz -> Clocking Wizard PLL (8 MHz) -> BUFGCE (gated by locked) -> /8,000,000 divider -> 1 Hz -> 3-bit counter -> LEDs
```

- PLL-based clock generation with `locked` status
- Safe clock gating through `BUFGCE`
- 22-bit RTL clock divider and 3-bit counter
- Self-checking testbench that prints `ALL TESTS PASSED`

Contents: `FPGA.zip` (Vivado sources), `readme.md` (detailed project notes and Clocking Wizard setup), `FPGA_Project_Report.pdf`.

---

## 6. Zynq HW/SW Co-Design (NAND)

**Folder:** `HW_SW_NAND_Project/`

A hardware/software co-design on the Zynq-7000 (ZedBoard, xc7z020). A 2-input **AND** gate is built in the FPGA fabric as custom Verilog IP, and a bare-metal C application on the ARM Cortex-A9 reads the result through AXI GPIO, inverts it in software, and drives an LED:

```
LD0 = NOT (SW0 AND SW1)
```

- Vivado 2018.2 block design with PS7, AXI GPIO, and the custom AND IP
- Xilinx SDK bare-metal application (`inv_logic.c`)
- Pin constraints for the switches and LED

Contents: `HW_SW_NAND_Project.md` (full description), `hw_sw_part1.rar` and `hw_sw_part2.rar` (Vivado and SDK project), `Zynq_HW_SW_NAND_Project_Report.pdf`.

---

## 7. SDF FFT-16 Architecture

**Folder:** `sdf_fft_arch_4stage_project/`

A radix-2 **Single-path Delay Feedback (SDF) FFT**, developed from a fixed-point MATLAB reference model through parameterized RTL and a class-based verification environment.

**Architecture**
- 4 pipelined stages (log2 N), with feedback delays N/2, N/4, ..., 1
- Each stage: shift register, butterfly, twiddle ROM, complex multiplier, stage controller
- Bit-reversed output register file produces natural-order frequency bins
- Parameterized FFT size and per-stage fixed-point formats
- Latency of 2N - 1 clocks to the first valid frame, then one frame every N clocks

| Folder | Contents |
|---|---|
| `matlab files/` | Reference model `sdf_fft16_core.m`, fixed-point type table, word-length minimization, testbench, MEX build, generated stimulus (`sdf_fft16_fixed_io.txt`) |
| `RTL/` | `sdf_fft_top`, `sdf_stage`, `sdf_stage_ctrl`, `generic_butterfly`, `generic_cmult`, `twiddle_rom`, `fixed_round_sat` |
| `class based env/` | Interface, package, stimulus, driver, monitor, scoreboard, env, `fft_tb_top`, `run_sim.do` |
| `extra files/` | Fixed-point helper script |
| `persentation/` | Project presentation (`.pptx`) |

The scoreboard compares every FFT bin from the RTL against the expected MATLAB fixed-point output, frame by frame.

**Run the RTL verification (QuestaSim/ModelSim):**
```bash
cd "sdf_fft_arch_4stage_project/class based env"
vsim -do run_sim.do
# Override the number of frames:
vsim -do run_sim.do +NUM_FRAMES=10
```

---

## 8. 64-QAM Baseband Communication Link

**Folder:** `64-QAM Baseband Communication Link Project/`

A complete MATLAB model of a 64-QAM link over a dispersive channel with AWGN, comparing a fixed linear equalizer, an LMS adaptive equalizer, and fixed-point implementations.

**Configuration** (`config.m`, single source of truth)
- 64-QAM, 6 bits/symbol, 120,000 bits per run, fixed random seed (42)
- SNR sweep of 10 to 30 dB in 2 dB steps
- FIR channel `h = [1, 0.45, 0.2]`, normalized to unit energy
- **Version 1:** fixed linear equalizer (ZF / LS / MMSE), 11 taps, decision delay 3
- **Version 2:** LMS adaptive equalizer, step size 0.01, 11 taps, 2,000 training symbols, plus step-size and tap-length sweeps and a mid-run channel change
- **Fixed-point study:** 16, 12 and 8-bit word lengths with range analysis, rounding and saturation

**Code layout:** `tx/`, `rx/`, `channel/`, `equalizer/`, `metrics/` (BER, SER, EVM, MSE, alignment), `fixedpoint/`, `plots/`, `validation/`, plus `main_version1.m`, `main_version2.m` and `run_all.m`.

**Outputs** (saved automatically under `results/`)
- `figures/`: constellations, channel response, BER/SER/EVM/MSE curves, LMS learning curves and tracking, fixed vs. floating-point comparisons
- `data/`: `.csv` and `.mat` results for each study
- `reports/`: integer-part (range) report and automated validation report (56 of 56 checks passed in the included run)
- `final_documents/`: final presentation and project report

**Run (MATLAB):**
```matlab
cd('64-QAM Baseband Communication Link Project')
run_all
```

---

## Tools and Requirements

| Purpose | Tool |
|---|---|
| RTL simulation | QuestaSim / ModelSim, Icarus Verilog |
| Python verification | Python 3, cocotb |
| FPGA / SoC | Xilinx Vivado (2018.2 for the Zynq project), Xilinx SDK |
| DSP modeling | MATLAB (Fixed-Point Designer is needed for the fixed-point FFT and QAM studies) |

---

## Notes on Large Files

- `hw_sw_part1.rar` and `hw_sw_part2.rar` (about 26 MB combined) and `FPGA.zip` are archives. For a cleaner repo, extract them, or track them with Git LFS.
- Compiled MEX binaries (`*.mexw64`) are Windows-only and can be regenerated from the `.m` sources.
- Simulator output folders (`work/`, `sim_build/`, `*.wlf`, `*.vcd`) are generated files and should not be committed.

---

## Author

## George Jan George
