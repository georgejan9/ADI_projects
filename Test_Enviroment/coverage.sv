// Functional Coverage Collector for ALU Verification
`ifndef COVERAGE_SV
`define COVERAGE_SV

`include "transaction.sv"

class alu_coverage #(parameter size = 16);
  // Current transaction handles for sampling
  bit signed [size-1:0] A;
  bit signed [size-1:0] B;
  bit        [1:0]      sel;
  bit signed [size:0]   OUT;
  bit                   Arith;
  bit                   Logic;
  bit                   rst;

  // Covergroup definition
  covergroup alu_cg;
    option.per_instance = 1;
    option.name = "ALU_Functional_Coverage";

    // 1. sel operation encodings
    cover_sel: coverpoint sel {
      bins ADD_OP = {2'b00};
      bins SUB_OP = {2'b01};
      bins AND_OP = {2'b10};
      bins OR_OP  = {2'b11};
    }

    // 2. All 12 sel transitions (sel_prev -> sel_curr)
    cover_sel_trans: coverpoint sel {
      bins trans_00_01 = (2'b00 => 2'b01);
      bins trans_00_10 = (2'b00 => 2'b10);
      bins trans_00_11 = (2'b00 => 2'b11);
      bins trans_01_00 = (2'b01 => 2'b00);
      bins trans_01_10 = (2'b01 => 2'b10);
      bins trans_01_11 = (2'b01 => 2'b11);
      bins trans_10_00 = (2'b10 => 2'b00);
      bins trans_10_01 = (2'b10 => 2'b01);
      bins trans_10_11 = (2'b10 => 2'b11);
      bins trans_11_00 = (2'b11 => 2'b00);
      bins trans_11_01 = (2'b11 => 2'b01);
      bins trans_11_10 = (2'b11 => 2'b10);
    }

    // 3. Arith flag coverage (1 iff sel=00/01)
    cover_arith: coverpoint Arith {
      bins low  = {0};
      bins high = {1};
    }

    // 4. Logic flag coverage (1 iff sel=10/11)
    cover_logic: coverpoint Logic {
      bins low  = {0};
      bins high = {1};
    }

    // 5. Input A Corner Values
    cover_A_corners: coverpoint A {
      bins zero      = {0};
      bins max_pos   = {32767};
      bins max_neg   = {-32768};
      bins minus_one = {-1};
      bins normal    = default;
    }

    // 6. Input B Corner Values
    cover_B_corners: coverpoint B {
      bins zero      = {0};
      bins max_pos   = {32767};
      bins max_neg   = {-32768};
      bins minus_one = {-1};
      bins normal    = default;
    }

    // 7. Equal operands check
    cover_equal_operands: coverpoint (A == B) {
      bins equal     = {1};
      bins unequal   = {0};
    }

    // 8. Cross Coverage: A corners x B corners x sel
    cross_A_B_sel: cross cover_A_corners, cover_B_corners, cover_sel;

    // 9. Extra MSB (Carry/Borrow/Overflow) coverage for arithmetic vs logic
    cover_MSB: coverpoint OUT[size] {
      bins msb_0 = {0};
      bins msb_1 = {1};
    }

    // 10. Reset signal coverage
    cover_rst: coverpoint rst {
      bins asserted   = {0};
      bins deasserted = {1};
    }
  endgroup

  // Constructor
  function new();
    alu_cg = new();
  endfunction

  // Sample function
  function void sample(transaction #(size) trans);
    this.A     = trans.A;
    this.B     = trans.B;
    this.sel   = trans.sel;
    this.OUT   = trans.OUT;
    this.Arith = trans.Arith;
    this.Logic = trans.Logic;
    this.rst   = trans.rst;
    alu_cg.sample();
  endfunction

  // Function to return current coverage percentage
  function real get_coverage();
    return alu_cg.get_inst_coverage();
  endfunction
endclass

`endif
