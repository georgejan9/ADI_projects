# Parameterized ALU SystemVerilog Verification Environment

This repository contains a full Class-Based SystemVerilog Testbench and Functional Coverage Environment designed to verify a parameterized Arithmetic Logic Unit (ALU) Design Under Test (DUT)[cite: 1, 2, 4, 6].

---

## 📌 Features & Architectural Highlights

* **Parameterized Design Support:** Configurable operand bit-width (`parameter size = 16`)[cite: 1, 2].
* **Class-Based Environment Hierarchy:** Built using modular components (`Generator`, `Driver`, `Monitor`, `Scoreboard`, `Agent`, `Environment`)[cite: 1, 5, 6, 7, 8, 9].
* **Clocking Blocks & Modports:** Uses SystemVerilog interfaces with clocking blocks (`cb_driver`, `cb_monitor`) and modports to eliminate race conditions.
* **Asynchronous Reset Injection:** Supports real-time mid-operation asynchronous reset pulse driving and checks reset recovery behavior[cite: 3, 5, 6].
* **Comprehensive Functional Coverage:** 
  * Covers all `sel` operation encodings (`ADD`, `SUB`, `AND`, `OR`).
  * Explicit state transition tracking across all 12 combinations of `sel` toggling[cite: 4].
  * Extremum corner coverage (`0`, `MAX_POS`, `MAX_NEG`, `-1`)[cite: 4].
  * Cross-coverage between inputs and operations (`cross_A_B_sel`)[cite: 4].
* **Self-Checking Scoreboard:** 
  * Golden reference model calculation.
  * Checks mutual exclusivity between `Arith` and `Logic` output flags (`Arith ^ Logic == 1`)[cite: 9].
  * Validates zero-extension on MSB during logical operations (`OUT[size] == 0`)[cite: 9].

---

## 🏗️ Architecture & Component Overview

```text
                          +---------------------------------------------------+
                          |                    ENVIRONMENT                    |
                          |                                                   |
                          |   +-----------------------+     +-------------+   |
                          |   |         AGENT         |     |             |   |
                          |   |                       |     |             |   |
  +------------------+    |   |  +---------------+    |     |             |   |
  |                  |    |   |  |   Generator   |    |     |             |   |
  |  alu_interface   |<======>|  +-------+-------+    |     |             |   |
  |  (Clocking &     |    |   |          | gen2driv   |     | Scoreboard  |   |
  |   Modports)      |    |   |          v (Mailbox)  |     | & Coverage  |   |
  |                  |    |   |  +---------------+    |     |             |   |
  +--------+---------+    |   |  |    Driver     |    |     |             |   |
           |              |   |  +---------------+    |     |             |   |
           |              |   |                       |     |             |   |
           |              |   |  +---------------+    |     |             |   |
           |              |   |  |    Monitor    +--------->|             |   |
           |              |   |  +---------------+    |     |             |   |
           |              |   +-----------------------+     +-------------+   |
           |              +---------------------------------------------------+
           v
   +---------------+
   |   ALU DUT     |
   +---------------+
