// Transaction Class representing the stimulus and sampled data packet
`ifndef TRANSACTION_SV
`define TRANSACTION_SV

typedef enum bit [3:0] {
  ADD_OP,
  SUB_OP,
  AND_OP,
  OR_OP,
  OVERFLOW_CORNER,
  UNDERFLOW_CORNER,
  SEL_TOGGLE,
  CORNER_VALS,
  FULLY_RANDOM
} scenario_t;

class transaction #(parameter size = 16);
  // Scenario type selector
  rand scenario_t scenario;

  // Stimulus inputs (randomized)
  rand bit signed [size-1:0] A;
  rand bit signed [size-1:0] B;
  rand bit        [1:0]      sel;

  // DUT outputs (sampled)
  bit signed [size:0] OUT;
  bit                 Arith;
  bit                 Logic;
  bit                 rst; // Monitor sampled reset state

  // Corner values constants for 16-bit
  localparam bit signed [size-1:0] MAX_POS = (1 << (size-1)) - 1; // 32767
  localparam bit signed [size-1:0] MAX_NEG = -(1 << (size-1));    // -32768
  localparam bit signed [size-1:0] ZERO    = 0;
  localparam bit signed [size-1:0] MINUS_1 = -1;

  // Constraints based on scenario
  constraint scenario_c {
    soft scenario == FULLY_RANDOM;

    if (scenario == ADD_OP) {
      sel == 2'b00;
    } else if (scenario == SUB_OP) {
      sel == 2'b01;
    } else if (scenario == AND_OP) {
      sel == 2'b10;
    } else if (scenario == OR_OP) {
      sel == 2'b11;
    } else if (scenario == OVERFLOW_CORNER) {
      sel == 2'b00;
      A inside {[MAX_POS-5000 : MAX_POS]};
      B inside {[10000 : MAX_POS]};
    } else if (scenario == UNDERFLOW_CORNER) {
      sel == 2'b01;
      A inside {[MAX_NEG : MAX_NEG+5000]};
      B inside {[10000 : MAX_POS]};
    } else if (scenario == CORNER_VALS) {
      A inside {ZERO, MAX_POS, MAX_NEG, MINUS_1};
      B inside {ZERO, MAX_POS, MAX_NEG, MINUS_1};
    }
  }

  // Display function
  function void display(string name = "TRANSACTION");
    $display("[%0t] [%s] [%s] A = %0d (0x%0h), B = %0d (0x%0h), sel = 2'b%0b | OUT = %0d (0x%0h), Arith = %0b, Logic = %0b (rst=%0b)",
             $time, name, scenario.name(), A, A, B, B, sel, OUT, OUT, Arith, Logic, rst);
  endfunction

  // Deep copy function
  function transaction #(size) copy();
    transaction #(size) trans;
    trans = new();
    trans.scenario= this.scenario;
    trans.A       = this.A;
    trans.B       = this.B;
    trans.sel     = this.sel;
    trans.OUT     = this.OUT;
    trans.Arith   = this.Arith;
    trans.Logic   = this.Logic;
    trans.rst     = this.rst;
    return trans;
  endfunction
endclass

`endif
