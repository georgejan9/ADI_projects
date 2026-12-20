# Verification Plan for Parameterized ALU

This document outlines the verification specification, functional coverage goals, sequence generation strategies, and test scenarios for the Parameterized Arithmetic Logic Unit (ALU)[cite: 11].

---

## 📌 1. Design Overview & Specification

* **Module Type:** Parameterized ALU (Default width `size = 16` bits)[cite: 11].
* **Supported Operations:** 2 Arithmetic operations and 2 Logic operations[cite: 11].
* **Reset:** Asynchronous, Active-Low (`rst`)[cite: 11].
* **Data Widths:** 
  * Operands `A` and `B` are signed inputs of width `size`[cite: 11].
  * Output `OUT` is `size + 1` bits wide (one bit wider than inputs)[cite: 11].
* **Output Latency:** Registered outputs (`OUT`, `Arith`, `Logic`) at `posedge clk`[cite: 11]. Combinational results appear on the outputs exactly **one clock cycle later**[cite: 11]. The checker compares sampled outputs against the **previous cycle's** inputs[cite: 11].

### Operation Mapping

| `sel` | Operation | `OUT_comb` | `Arith_comb` | `Logic_comb` | Description / Notes |
| :---: | :---: | :---: | :---: | :---: | :--- |
| `00` | Addition | $A + B$ | `1` | `0` | Sign-extended addition. Extra MSB carries signed overflow/carry-out[cite: 11]. |
| `01` | Subtraction | $A - B$ | `1` | `0` | Sign-extended subtraction. Extra MSB carries borrow/overflow[cite: 11]. |
| `10` | Bitwise AND | `{1'b0, A & B}` | `0` | `1` | Bitwise AND with zero-extended MSB (MSB is architecturally `0`)[cite: 11]. |
| `11` | Bitwise OR | `{1'b0, A \| B}` | `0` | `1` | Bitwise OR with zero-extended MSB (MSB is architecturally `0`)[cite: 11]. |

---

## 🚦 2. Signal Checkers & Rule Specifications

### 1. Reset (`rst`)
* **Asynchronous Check:** When `rst` is asserted (`0`), `OUT`, `Arith`, and `Logic` must immediately drive to `0`, independent of `clk`[cite: 11].
* **Recovery Timing:** Reset removal/recovery timing relative to `clk` must be checked for glitches when deasserted near clock edges[cite: 11].

### 2. Operands (`A`, `B`)
* Must be driven across the complete signed dynamic range: `0`, Max Positive ($2^{\text{size}-1}-1$), Max Negative ($-2^{\text{size}-1}$), `-1` (all ones), and random values[cite: 11].

### 3. Output (`OUT`)
* **Reset State:** Must be `0` asynchronously during active reset[cite: 11].
* **Synchronous Check:** At `posedge clk` (with reset deasserted), `OUT` must match the reference result calculated from the **previous cycle's** `A`, `B`, and `sel`[cite: 11].
* **MSB Checks:**
  * For `sel = 10/11` (Logic): MSB (`OUT[size]`) must strictly be `0`[cite: 11].
  * For `sel = 00/01` (Arithmetic): Compare extra MSB against a wider reference model to verify signed overflow/carry/borrow behavior[cite: 11].

### 4. Operation Flags (`Arith`, `Logic`)
* **Reset State:** Both flags must immediately reset to `0`[cite: 11].
* **Synchronous Check:**
  * `Arith` = `1` iff previous-cycle `sel` was `00` or `01`, else `0`[cite: 11].
  * `Logic` = `1` iff previous-cycle `sel` was `10` or `11`, else `0`[cite: 11].
* **Mutual Exclusivity:** `Arith` and `Logic` must never be high simultaneously[cite: 11]. When reset is deasserted, exactly one flag must be high every cycle (`Arith ^ Logic == 1`)[cite: 11].

---

## 🎯 3. Functional Coverage Plan

### Opcodes & Flags
* **Opcode Encodings:** Cover all 4 values of `sel` (`00`, `01`, `10`, `11`)[cite: 11].
* **Opcode Transitions:** Cover all 12 legal value-to-value transitions (`sel_prev` $\rightarrow$ `sel_curr`) to detect combinational timing hazards/glitches during switching[cite: 11].
* **Flag Coverage:** 
  * `Arith`: Toggle coverage between `0` and `1`[cite: 11].
  * `Logic`: Toggle coverage between `0` and `1`[cite: 11].

### Operands & Corners
* **Operand Extremes (`A`, `B`):** `0`, Max Positive, Max Negative, `-1` (all ones), and equal operands (`A == B`)[cite: 11].
* **Cross Coverage:** Cross-coverage of `A` corner values $\times$ `B` corner values $\times$ `sel` encodings[cite: 11].

### Output Characteristics
* **Arithmetic Extremes:**
  * Signed overflow occurrence during addition (`sel = 00`)[cite: 11].
  * Signed underflow occurrence during subtraction (`sel = 01`)[cite: 11].
* **MSB Coverage:**
  * Extra MSB equal to `0` and `1` for arithmetic operations[cite: 11].
  * Extra MSB equal to `0` (only valid value) for logic operations[cite: 11].

### Environment & Parameters
* **Reset Interactions:**
  * Asserted (`0`) and Deasserted (`1`) states[cite: 11].
  * Mid-operation reset assertion while `sel`, `A`, and `B` are actively toggling[cite: 11].
  * Reset deassertion timing variations across clock phases (recovery testing)[cite: 11].
* **Parameter Widths:** Coverage across multiple instantiated bit-widths (e.g., `4`, `8`, `16`, `32`)[cite: 11].

---

## 🎲 4. Sequences & Test Scenarios

### Sequence Definitions
1. **Reset Sequence:** Asserts `RST = 0`[cite: 11].
2. **Addition Sequence:** Sets `sel = 00` with signed random/corner `A` and `B`[cite: 11].
3. **Subtraction Sequence:** Sets `sel = 01` with signed random/corner `A` and `B`[cite: 11].
4. **ANDing Sequence:** Sets `sel = 10` with randomized inputs[cite: 11].
5. **ORing Sequence:** Sets `sel = 11` with randomized inputs[cite: 11].
6. **Overflow-Corner Sequence:** Sets `sel = 00` constrained to force positive signed overflow[cite: 11].
7. **Underflow-Corner Sequence:** Sets `sel = 01` constrained to force signed underflow[cite: 11].
8. **Sel-Toggling Sequence:** Toggles `sel` every cycle across all 4 values in randomized order[cite: 11].
9. **Reset-During-Operation Sequence:** Asserts asynchronous reset unaligned to `clk` while inputs are changing[cite: 11].

---

### Executable Test Scenarios

| Scenario | Description | Target / Goal |
| :--- | :--- | :--- |
| **Scenario 1** | Addition Sequence | Test addition execution and verify carry/overflow bit output[cite: 11]. |
| **Scenario 2** | Subtraction Sequence | Test subtraction execution and verify borrow/overflow bit output[cite: 11]. |
| **Scenario 3** | ANDing Sequence | Test AND logic function and verify MSB zero-extension (`OUT[size] == 0`)[cite: 11]. |
| **Scenario 4** | ORing Sequence | Test OR logic function and verify MSB zero-extension (`OUT[size] == 0`)[cite: 11]. |
| **Scenario 5** | Overflow $\rightarrow$ Underflow Sequence | Validate boundary limits (Max Pos, Max Neg, `-1`, `0`) under overflow/underflow conditions[cite: 11]. |
| **Scenario 6** | Sel-Toggling Sequence ($\ge 20$ cycles) | Rapidly switch opcodes back-to-back; verify `Arith`/`Logic` mutual exclusivity and 1-cycle latency under continuous changing states[cite: 11]. |
| **Scenario 7** | Interrupted Addition/Subtraction Sequence | Inject unaligned asynchronous resets mid-operation during active calculations; verify clean reset recovery[cite: 11]. |
| **Scenario 8** | Mixed Random & Stress Regression | Execute $\ge 50$ transactions with random `sel`, `A`, `B` (including corner cases), interleaved with random resets for general regression testing[cite: 11]. |
