# Zynq-7000 Hardware/Software Co-Design — NAND Gate (ZedBoard)

A minimal hardware/software co-design example on the Xilinx Zynq-7000 SoC (ZedBoard). A two-input **AND** gate is implemented in the FPGA fabric (PL) as custom Verilog IP; a bare-metal C application running on the ARM Cortex-A9 (PS) reads that result over AXI GPIO, **inverts** it in software, and drives an LED — so the end-to-end system behaves as a **NAND** gate, with the function split across hardware and software.

```
SW0 ─┐
     ├─▶ and_hw (PL, Verilog)  ── out_and ─▶ AXI GPIO 0 (in) ─▶ PS7 (ARM) ── invert ──▶ AXI GPIO 1 (out) ─▶ LD0
SW1 ─┘
```

**LD0 = NOT ( SW0 AND SW1 ) = SW0 NAND SW1**

---

## Project Info

| | |
|---|---|
| **Project name** | `hw_sw` |
| **Vivado version** | 2018.2 (HLx Editions) |
| **Software IDE** | Xilinx SDK (Eclipse-based, bare-metal) |
| **Target board** | ZedBoard Zynq Evaluation and Development Kit (Rev 1.4) |
| **Target device** | xc7z020 (Zynq-7000, dual ARM Cortex-A9 + Artix-7 class PL) |
| **Project path** | `D:\_ADI_\Assignment\hardware_software\hw_sw` |

---

## Repository / Project Structure

```
hw_sw/
├── hw_sw.srcs/
│   ├── sources_1/
│   │   ├── new/
│   │   │   └── and_hw.v            # Custom AND-gate RTL module
│   │   └── bd/
│   │       └── design_1/
│   │           └── design_1.bd     # IP Integrator block design
│   └── constrs_1/
│       └── new/
│           └── constraint.xdc      # Pin constraints (switches + LED)
├── hw_sw.runs/
│   ├── synth_1/                    # Synthesis run
│   └── impl_1/                     # Implementation run + bitstream
│       └── design_1_wrapper.bit
├── design_1_wrapper_hw_platform_0/ # Exported hardware platform (SDK)
│   ├── design_1_wrapper.bit
│   └── system.hdf
└── inv_logic/                      # SDK bare-metal application
    ├── src/
    │   └── inv_logic.c
    └── inv_logic_bsp/               # Board Support Package
```

---

## Hardware Design

### 1. RTL: `and_hw.v`
Custom combinational 2-input AND gate, packaged as reusable IP (`and_hw_v1_0`):

```verilog
module and_hw (
    input  wire in1, in2,
    output wire out_and
);
    assign out_and = in1 & in2 ;
endmodule
```

### 2. Block Design (`design_1.bd`)
Built in Vivado IP Integrator with the following IP:

| IP Instance | Type | Role |
|---|---|---|
| `processing_system7_0` | ZYNQ7 Processing System (v5.5) | ARM Cortex-A9 PS, configured with the ZedBoard board preset |
| `and_hw_0` | Custom AND gate (`and_hw_v1_0`) | Combines `in1`/`in2` into `out_and` in the PL fabric |
| `axi_gpio_0` | AXI GPIO (v2.0) | Input channel — PS reads `out_and` |
| `axi_gpio_1` | AXI GPIO (v2.0) | Output channel — PS drives the LED |
| `ps7_0_axi_periph` | AXI Interconnect | Auto-inserted by Connection Automation to fan `M_AXI_GP0` out to both GPIOs |
| `rst_ps7_0_100M` | Processor System Reset | Auto-inserted synchronized reset for interconnect/peripherals |

Wiring summary:
- Top-level ports `in1`, `in2` → `and_hw_0` inputs directly (external, not routed through the PS)
- `and_hw_0/out_and` → `axi_gpio_0` GPIO input (`gpio_io_i[0:0]`)
- `axi_gpio_1` GPIO output (`gpio_io_o_0[0:0]`) → top-level external output port

Design was validated with **Validate Design** (no errors or critical warnings).

### 3. Constraints (`constraint.xdc`)

| Signal | Package Pin | Board Resource |
|---|---|---|
| `in1` | F22 | SW0 (slide switch) |
| `in2` | G22 | SW1 (slide switch) |
| `gpio_io_o_0` | T22 | LD0 (LED) |

### 4. Implementation
Design was synthesized and implemented for the `xc7z020` device; bitstream `design_1_wrapper.bit` was generated via **Generate Bitstream**, and the hardware platform was exported (bit file + `.hdf`) for use in Xilinx SDK.

---

## Software Design

### `inv_logic.c` (bare-metal, standalone BSP, `XGpio` driver)

```c
#include <stdio.h>
#include "platform.h"
#include "xil_printf.h"
#include "xgpio.h"
#include "xparameters.h"

int main()
{
    init_platform();

    XGpio input, output;
    int a;   // the input to the inverter
    int y;   // output from the inverter

    XGpio_Initialize(&input,  XPAR_AXI_GPIO_0_DEVICE_ID);  // set the input address
    XGpio_Initialize(&output, XPAR_AXI_GPIO_1_DEVICE_ID);  // set the output address

    XGpio_SetDataDirection(&input,  1, 1);  // channel 1 in the AXI GPIO, 1 is i/p
    XGpio_SetDataDirection(&output, 1, 0);  // channel 1 in the AXI GPIO, 0 is o/p

    while (1)
    {
        a = XGpio_DiscreteRead(&input, 1);   // read the input value and set it in "a"
        y = ~a;                              // invert "a" and set it in "y"
        XGpio_DiscreteWrite(&output, 1, y);  // set the output to "y"
    }

    cleanup_platform();
    return 0;
}
```

**What it does:**
1. Binds `input`/`output` `XGpio` driver instances to `axi_gpio_0` / `axi_gpio_1` using the auto-generated device IDs in `xparameters.h`.
2. Sets channel 1 of `input` as an input and channel 1 of `output` as an output.
3. Continuously polls the AND-gate result, bitwise-inverts it, and writes it back out — driving the LED with `NOT(SW0 AND SW1)` in real time.

---

## How to Rebuild This Project

### Hardware (Vivado)
1. Open Vivado 2018.2 → **File → New Project** → RTL Project.
2. Add `and_hw.v` under Design Sources.
3. **IP Integrator → Create Block Design** (`design_1`).
4. Add the **ZYNQ7 Processing System** IP; run **Block Automation** and apply the ZedBoard board preset.
5. Add `and_hw_0` (your custom module) to the canvas.
6. Add two **AXI GPIO** IPs (`axi_gpio_0`, `axi_gpio_1`).
7. Wire `in1`/`in2` external → `and_hw_0`; `out_and` → `axi_gpio_0` GPIO input; make `axi_gpio_1` GPIO output external.
8. Run **Connection Automation**, then **Validate Design**.
9. Add `constraint.xdc` with the pin mappings above.
10. Run **Synthesis → Implementation → Generate Bitstream**.
11. **File → Export → Export Hardware** (include bitstream) to produce the `.hdf`/hardware platform.

### Software (Xilinx SDK)
1. Launch **Xilinx SDK**, pointed at the exported hardware platform.
2. **File → New → Application Project** (`inv_logic`), template: *Empty Application*, with an auto-generated BSP (`inv_logic_bsp`).
3. Replace `src/inv_logic.c` with the source above.
4. Connect to the board (JTAG via the hardware server / QEMU TCF Client) and **Program FPGA** with `design_1_wrapper.bit`.
5. **Run As → Launch on Hardware (System Debugger)**.
6. Toggle **SW0**/**SW1** and observe **LD0** = NAND(SW0, SW1).

---

## Verification / Expected Behavior

| SW0 | SW1 | AND (hardware) | LD0 = NOT(AND) |
|:---:|:---:|:---:|:---:|
| 0 | 0 | 0 | **1 (LED ON)** |
| 0 | 1 | 0 | **1 (LED ON)** |
| 1 | 0 | 0 | **1 (LED ON)** |
| 1 | 1 | 1 | **0 (LED OFF)** |

---

## Key Concept Demonstrated

This project illustrates **hardware/software partitioning** on a Zynq SoC:
- The **AND** term is evaluated combinationally in the **PL fabric** for deterministic, single-cycle behavior.
- The **inversion** and I/O sequencing are handled flexibly in **embedded software** on the PS, communicating with the PL over the AXI4-Lite bus through two independent AXI GPIO channels.

Together they form a complete **NAND gate**, split across hardware and software domains.
