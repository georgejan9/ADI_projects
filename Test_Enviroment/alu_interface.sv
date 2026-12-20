// SystemVerilog Interface for ALU DUT with Async Reset Driver Support
`ifndef ALU_INTERFACE_SV
`define ALU_INTERFACE_SV

interface alu_interface #(parameter size = 16) (input logic clk, input logic rst);
  // Stimulus & Response Signals
  logic signed [size-1:0] A;
  logic signed [size-1:0] B;
  logic        [1:0]      sel;
  logic signed [size:0]   OUT;
  logic                   Arith;
  logic                   Logic;

  // Driver controllable async reset pulse
  logic rst_n_driver = 1'b1;
  logic effective_rst;
  assign effective_rst = rst && rst_n_driver;

  // Clocking block for Driver
  clocking cb_driver @(posedge clk);
    default input #1step output #1ns;
    output A, B, sel;
  endclocking

  // Clocking block for Monitor
  clocking cb_monitor @(posedge clk);
    default input #1step output #1ns;
    input A, B, sel, OUT, Arith, Logic, effective_rst;
  endclocking

  // Modports
  modport DRIVER (clocking cb_driver, input clk, input effective_rst);
  modport MONITOR(clocking cb_monitor, input clk, input effective_rst);
endinterface

`endif
