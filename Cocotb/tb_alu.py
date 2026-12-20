"""
Cocotb Testbench for Parameterized Signed ALU (ALU.sv)
======================================================
This testbench implements full verification of the 16-bit signed ALU:
  - Reset verification (asynchronous active-low)
  - Arithmetic operations: Addition (sel=00) & Subtraction (sel=01)
  - Logic operations: Bitwise AND (sel=10) & Bitwise OR (sel=11)
  - Overflow/Underflow carry bit checks on MSB
  - Operation flags: Arith & Logic mutual exclusivity
  - Corner cases & Boundary values
  - Random mixed transaction sequence
"""

import random
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import Timer, RisingEdge, FallingEdge

# Design Parameters
SIZE = 16
OUT_BITS = SIZE + 1
MIN_SIGNED = -(1 << (SIZE - 1))  # -32768
MAX_SIGNED = (1 << (SIZE - 1)) - 1  # 32767


def to_signed(val, bits):
    """Convert an integer value to a signed integer of a given bit width."""
    val = val & ((1 << bits) - 1)
    if val & (1 << (bits - 1)):
        val -= (1 << bits)
    return val


def alu_ref_model(A, B, sel, size=SIZE):
    """
    Python reference model for the ALU design.
    Returns (expected_out, expected_arith, expected_logic).
    """
    out_bits = size + 1
    # Ensure inputs are signed integers within bounds
    A_signed = to_signed(A, size)
    B_signed = to_signed(B, size)

    if sel == 0:  # Addition (A + B)
        raw_res = A_signed + B_signed
        expected_out = to_signed(raw_res, out_bits)
        expected_arith = 1
        expected_logic = 0
    elif sel == 1:  # Subtraction (A - B)
        raw_res = A_signed - B_signed
        expected_out = to_signed(raw_res, out_bits)
        expected_arith = 1
        expected_logic = 0
    elif sel == 2:  # Bitwise AND ({1'b0, A & B})
        res_16 = (A_signed & ((1 << size) - 1)) & (B_signed & ((1 << size) - 1))
        expected_out = res_16  # MSB (bit size) is 0
        expected_arith = 0
        expected_logic = 1
    elif sel == 3:  # Bitwise OR ({1'b0, A | B})
        res_16 = (A_signed & ((1 << size) - 1)) | (B_signed & ((1 << size) - 1))
        expected_out = res_16  # MSB (bit size) is 0
        expected_arith = 0
        expected_logic = 1
    else:  # Default case
        expected_out = 0
        expected_arith = 0
        expected_logic = 0

    return expected_out, expected_arith, expected_logic


async def reset_dut(dut):
    """Helper coroutine to apply active-low reset to DUT."""
    dut.rst.value = 0
    dut.A.value = 0
    dut.B.value = 0
    dut.sel.value = 0
    await Timer(15, units="ns")
    dut.rst.value = 1
    await RisingEdge(dut.clk)
    dut._log.info("DUT Reset complete.")


@cocotb.test()
async def test_alu_reset(dut):
    """SC-01: Verify Asynchronous Active-Low Reset Behavior."""
    # Start 10ns clock
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())

    dut._log.info("--- Starting Test: Asynchronous Reset ---")
    await reset_dut(dut)

    # Drive non-zero inputs
    dut.A.value = 100
    dut.B.value = 200
    dut.sel.value = 0
    await RisingEdge(dut.clk)

    # Assert reset asynchronously mid-clock cycle
    await Timer(3, units="ns")
    dut.rst.value = 0
    await Timer(1, units="ns")

    # Check immediate reset state
    assert int(dut.OUT.value) == 0, f"OUT not reset asynchronously! Got {int(dut.OUT.value)}"
    assert int(dut.Arith.value) == 0, f"Arith not reset! Got {int(dut.Arith.value)}"
    assert int(dut.Logic.value) == 0, f"Logic not reset! Got {int(dut.Logic.value)}"

    # Re-enable reset
    dut.rst.value = 1
    await RisingEdge(dut.clk)
    dut._log.info("PASS: Asynchronous Reset test completed.")


@cocotb.test()
async def test_alu_addition(dut):
    """SC-02: Verify Addition Operation (sel=00) and Carry/Overflow Bit."""
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    dut._log.info("--- Starting Test: Addition (sel=00) ---")
    await reset_dut(dut)

    test_vectors = [
        (10, 20),
        (-10, -20),
        (300, -150),
        (MAX_SIGNED, 1),        # Positive overflow
        (MIN_SIGNED, -1),       # Negative overflow
        (MAX_SIGNED, MAX_SIGNED)
    ]

    for A, B in test_vectors:
        dut.A.value = A
        dut.B.value = B
        dut.sel.value = 0  # ADD
        
        # Sample inputs for reference model
        exp_out, exp_arith, exp_logic = alu_ref_model(A, B, 0)
        
        await RisingEdge(dut.clk)
        await Timer(1, units="ns")  # Read after posedge

        actual_out = to_signed(int(dut.OUT.value), OUT_BITS)
        actual_arith = int(dut.Arith.value)
        actual_logic = int(dut.Logic.value)

        dut._log.info(f"ADD: A={A}, B={B} => OUT={actual_out} (Exp: {exp_out}), Arith={actual_arith}, Logic={actual_logic}")

        assert actual_out == exp_out, f"ADD Failed! A={A}, B={B}. Expected OUT={exp_out}, Got={actual_out}"
        assert actual_arith == exp_arith, f"Arith flag mismatch for ADD!"
        assert actual_logic == exp_logic, f"Logic flag mismatch for ADD!"

    dut._log.info("PASS: Addition tests completed.")


@cocotb.test()
async def test_alu_subtraction(dut):
    """SC-03: Verify Subtraction Operation (sel=01) and Underflow Bit."""
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    dut._log.info("--- Starting Test: Subtraction (sel=01) ---")
    await reset_dut(dut)

    test_vectors = [
        (50, 20),
        (20, 50),
        (-100, -50),
        (MIN_SIGNED, 1),        # Underflow
        (MAX_SIGNED, -1),       # Overflow on sub
        (1234, 1234)            # A == B => Result 0
    ]

    for A, B in test_vectors:
        dut.A.value = A
        dut.B.value = B
        dut.sel.value = 1  # SUB
        
        exp_out, exp_arith, exp_logic = alu_ref_model(A, B, 1)
        
        await RisingEdge(dut.clk)
        await Timer(1, units="ns")

        actual_out = to_signed(int(dut.OUT.value), OUT_BITS)
        actual_arith = int(dut.Arith.value)
        actual_logic = int(dut.Logic.value)

        dut._log.info(f"SUB: A={A}, B={B} => OUT={actual_out} (Exp: {exp_out}), Arith={actual_arith}, Logic={actual_logic}")

        assert actual_out == exp_out, f"SUB Failed! A={A}, B={B}. Expected OUT={exp_out}, Got={actual_out}"
        assert actual_arith == exp_arith, f"Arith flag mismatch for SUB!"
        assert actual_logic == exp_logic, f"Logic flag mismatch for SUB!"

    dut._log.info("PASS: Subtraction tests completed.")


@cocotb.test()
async def test_alu_and(dut):
    """SC-04: Verify Bitwise AND (sel=10) and MSB Zero Extension."""
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    dut._log.info("--- Starting Test: Bitwise AND (sel=10) ---")
    await reset_dut(dut)

    test_vectors = [
        (0x00FF, 0x0F0F),
        (0xFFFF, 0x1234),
        (-1, 0x5555),
        (MIN_SIGNED, MAX_SIGNED)
    ]

    for A, B in test_vectors:
        dut.A.value = A
        dut.B.value = B
        dut.sel.value = 2  # AND
        
        exp_out, exp_arith, exp_logic = alu_ref_model(A, B, 2)
        
        await RisingEdge(dut.clk)
        await Timer(1, units="ns")

        actual_out = int(dut.OUT.value)
        actual_arith = int(dut.Arith.value)
        actual_logic = int(dut.Logic.value)

        msb = (actual_out >> SIZE) & 1

        dut._log.info(f"AND: A=0x{A&0xFFFF:04X}, B=0x{B&0xFFFF:04X} => OUT=0x{actual_out:05X}, MSB={msb}")

        assert actual_out == exp_out, f"AND Failed! A={A}, B={B}. Expected=0x{exp_out:X}, Got=0x{actual_out:X}"
        assert msb == 0, f"AND MSB must be 0! Got {msb}"
        assert actual_arith == 0 and actual_logic == 1, f"Flag mismatch for AND!"

    dut._log.info("PASS: Bitwise AND tests completed.")


@cocotb.test()
async def test_alu_or(dut):
    """SC-05: Verify Bitwise OR (sel=11) and MSB Zero Extension."""
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    dut._log.info("--- Starting Test: Bitwise OR (sel=11) ---")
    await reset_dut(dut)

    test_vectors = [
        (0x00FF, 0x0F0F),
        (0xF000, 0x000F),
        (0x0000, 0x1234),
        (-1, 0x5555)
    ]

    for A, B in test_vectors:
        dut.A.value = A
        dut.B.value = B
        dut.sel.value = 3  # OR
        
        exp_out, exp_arith, exp_logic = alu_ref_model(A, B, 3)
        
        await RisingEdge(dut.clk)
        await Timer(1, units="ns")

        actual_out = int(dut.OUT.value)
        actual_arith = int(dut.Arith.value)
        actual_logic = int(dut.Logic.value)

        msb = (actual_out >> SIZE) & 1

        dut._log.info(f"OR: A=0x{A&0xFFFF:04X}, B=0x{B&0xFFFF:04X} => OUT=0x{actual_out:05X}, MSB={msb}")

        assert actual_out == exp_out, f"OR Failed! A={A}, B={B}. Expected=0x{exp_out:X}, Got=0x{actual_out:X}"
        assert msb == 0, f"OR MSB must be 0! Got {msb}"
        assert actual_arith == 0 and actual_logic == 1, f"Flag mismatch for OR!"

    dut._log.info("PASS: Bitwise OR tests completed.")


@cocotb.test()
async def test_alu_sel_toggling(dut):
    """SC-06: Verify Back-to-Back Operation Toggling & Flag Exclusivity."""
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    dut._log.info("--- Starting Test: Back-to-Back Sel Toggling ---")
    await reset_dut(dut)

    # Cycle through all sel values rapidly
    sel_sequence = [0, 1, 2, 3, 2, 0, 3, 1, 0, 2, 1, 3]

    for sel in sel_sequence:
        A = random.randint(MIN_SIGNED, MAX_SIGNED)
        B = random.randint(MIN_SIGNED, MAX_SIGNED)

        dut.A.value = A
        dut.B.value = B
        dut.sel.value = sel

        exp_out, exp_arith, exp_logic = alu_ref_model(A, B, sel)

        await RisingEdge(dut.clk)
        await Timer(1, units="ns")

        actual_arith = int(dut.Arith.value)
        actual_logic = int(dut.Logic.value)

        # Flag mutual exclusivity check
        assert actual_arith ^ actual_logic == 1, "Arith and Logic must be mutually exclusive!"
        assert actual_arith == exp_arith and actual_logic == exp_logic, "Flag mismatch during rapid toggling!"

    dut._log.info("PASS: Sel toggling & flag exclusivity verified.")


@cocotb.test()
async def test_alu_corner_cases(dut):
    """SC-07: Verify Extreme Corner Values (MIN_SIGNED, MAX_SIGNED, 0, -1)."""
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    dut._log.info("--- Starting Test: Corner Cases ---")
    await reset_dut(dut)

    corner_values = [0, MIN_SIGNED, MAX_SIGNED, -1]

    for A in corner_values:
        for B in corner_values:
            for sel in range(4):
                dut.A.value = A
                dut.B.value = B
                dut.sel.value = sel

                exp_out, exp_arith, exp_logic = alu_ref_model(A, B, sel)

                await RisingEdge(dut.clk)
                await Timer(1, units="ns")

                if sel in [0, 1]:
                    actual_out = to_signed(int(dut.OUT.value), OUT_BITS)
                else:
                    actual_out = int(dut.OUT.value)

                assert actual_out == exp_out, f"Corner case failed! A={A}, B={B}, sel={sel}"

    dut._log.info("PASS: All boundary corner cases verified.")


@cocotb.test()
async def test_alu_random_mixed(dut):
    """SC-08: Randomized Mixed Stimulus Regression (100 Cycles)."""
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    dut._log.info("--- Starting Test: Randomized Mixed Regression ---")
    await reset_dut(dut)

    for cycle in range(100):
        # Occasionally inject a random reset pulse
        if random.random() < 0.05:
            dut._log.info(f"Injecting random reset at cycle {cycle}")
            dut.rst.value = 0
            await Timer(random.randint(1, 8), units="ns")
            dut.rst.value = 1
            await RisingEdge(dut.clk)
            continue

        A = random.randint(MIN_SIGNED, MAX_SIGNED)
        B = random.randint(MIN_SIGNED, MAX_SIGNED)
        sel = random.randint(0, 3)

        dut.A.value = A
        dut.B.value = B
        dut.sel.value = sel

        exp_out, exp_arith, exp_logic = alu_ref_model(A, B, sel)

        await RisingEdge(dut.clk)
        await Timer(1, units="ns")

        if sel in [0, 1]:
            actual_out = to_signed(int(dut.OUT.value), OUT_BITS)
        else:
            actual_out = int(dut.OUT.value)

        actual_arith = int(dut.Arith.value)
        actual_logic = int(dut.Logic.value)

        assert actual_out == exp_out, f"Random test fail at cycle {cycle}! A={A}, B={B}, sel={sel}"
        assert actual_arith == exp_arith, f"Arith flag fail at cycle {cycle}"
        assert actual_logic == exp_logic, f"Logic flag fail at cycle {cycle}"

    dut._log.info("PASS: Randomized mixed regression completed successfully (100 cycles).")
