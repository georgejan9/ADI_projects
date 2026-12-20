import os
import sys
from pathlib import Path

try:
    from cocotb_tools.runner import get_runner
except ImportError:
    from cocotb.runner import get_runner

def run_alu_tests():
    # Use icarus verilator/simulator
    sim = os.getenv("SIM", "icarus")
    proj_path = Path(__file__).resolve().parent

    sources = [proj_path / "ALU.sv"]

    runner = get_runner(sim)
    
    print(f"=== Building ALU design with {sim} ===")
    runner.build(
        verilog_sources=sources,
        hdl_toplevel="ALU",
        always=True,
        build_dir=proj_path / "sim_build",
    )

    print(f"=== Running Cocotb Testsuite with {sim} ===")
    runner.test(
        hdl_toplevel="ALU",
        test_module="tb_alu",
        build_dir=proj_path / "sim_build",
    )

if __name__ == "__main__":
    run_alu_tests()
