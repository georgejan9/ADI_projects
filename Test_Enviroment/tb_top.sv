// Top-Level Testbench Module (test block in the verification architecture diagram)
`timescale 1ns/1ps

`include "alu_interface.sv"
`include "env.sv"

module tb_top;
  // Global Clock & Reset Signals
  bit clk;
  bit rst;

  // Clock generation (100MHz clock: 10ns period)
  always #5 clk = ~clk;

  // Global Reset sequence
  initial begin
    clk = 0;
    rst = 0; // Active low reset asserted
    #15;
    rst = 1; // Release reset
  end

  // Interface Instantiation
  alu_interface #(16) intf (.clk(clk), .rst(rst));

  // Device Under Test (DUT) Instantiation
  ALU #(.size(16)) dut (
    .A    (intf.A),
    .B    (intf.B),
    .sel  (intf.sel),
    .clk  (intf.clk),
    .rst  (intf.effective_rst),
    .OUT  (intf.OUT),
    .Arith(intf.Arith),
    .Logic(intf.Logic)
  );

  // Verification Environment Handle
  environment #(16) env;

  // Launch Verification Test Environment
  initial begin
    // Create environment with interface handle
    env = new(intf);
    
    // Execute environment tasks (runs all 8 verification plan scenarios)
    env.run();
  end

  // VCD Waveform dump generation for viewing signals
  initial begin
    $dumpfile("dump.vcd");
    $dumpvars(0, tb_top);
  end

endmodule
