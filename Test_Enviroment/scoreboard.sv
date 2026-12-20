// Scoreboard Class with Mutual Exclusivity, MSB Checks, and Functional Coverage Sampling
`ifndef SCOREBOARD_SV
`define SCOREBOARD_SV

`include "transaction.sv"
`include "coverage.sv"

class scoreboard #(parameter size = 16);
  // Mailbox handle from Monitor
  mailbox #(transaction #(size)) mon2scb;

  // Coverage Collector handle
  alu_coverage #(size) cov;

  // Verification statistics
  int no_transactions;
  int pass_count;
  int fail_count;

  // Reset history tracking for 1-cycle registered output latency
  bit prev_rst;

  // Expected reference values
  bit signed [size:0] expected_OUT;
  bit                 expected_Arith;
  bit                 expected_Logic;

  // Constructor
  function new(mailbox #(transaction #(size)) mon2scb);
    this.mon2scb         = mon2scb;
    this.no_transactions = 0;
    this.pass_count      = 0;
    this.fail_count      = 0;
    this.prev_rst        = 1'b1;
    this.cov             = new();
  endfunction

  // Golden Reference Calculation
  function void calc_expected(bit signed [size-1:0] A, bit signed [size-1:0] B, bit [1:0] sel);
    case (sel)
      2'b00: begin
        expected_OUT   = A + B;
        expected_Arith = 1'b1;
        expected_Logic = 1'b0;
      end
      2'b01: begin
        expected_OUT   = A - B;
        expected_Arith = 1'b1;
        expected_Logic = 1'b0;
      end
      2'b10: begin
        expected_OUT   = {1'b0, (A & B)};
        expected_Arith = 1'b0;
        expected_Logic = 1'b1;
      end
      2'b11: begin
        expected_OUT   = {1'b0, (A | B)};
        expected_Arith = 1'b0;
        expected_Logic = 1'b1;
      end
      default: begin
        expected_OUT   = 'b0;
        expected_Arith = 1'b0;
        expected_Logic = 1'b0;
      end
    endcase
  endfunction

  // Main checking task
  task main();
    transaction #(size) trans;
    forever begin
      mon2scb.get(trans);
      no_transactions++;

      // Sample functional coverage
      cov.sample(trans);

      // Reset assertion or reset-recovery cycle check
      if (!trans.rst || !prev_rst) begin
        if (trans.OUT === 0 && trans.Arith === 0 && trans.Logic === 0) begin
          $display("[SCOREBOARD PASS - RESET/RECOVERY] Reset/Recovery active: OUT=0 Arith=0 Logic=0");
          pass_count++;
        end else begin
          $error("[SCOREBOARD FAIL - RESET] Reset active/recovery but outputs non-zero: OUT=%0d Arith=%0b Logic=%0b",
                 trans.OUT, trans.Arith, trans.Logic);
          fail_count++;
        end
        prev_rst = trans.rst;
        continue;
      end

      prev_rst = trans.rst;

      // Compute expected reference results
      calc_expected(trans.A, trans.B, trans.sel);

      // 1. Arith / Logic Mutual Exclusivity Check
      if ((trans.Arith ^ trans.Logic) !== 1'b1) begin
        $error("[SCOREBOARD FAIL - MUTUAL EXCLUSIVITY] Arith and Logic violation! Arith=%0b Logic=%0b",
               trans.Arith, trans.Logic);
        fail_count++;
        continue;
      end

      // 2. Logic MSB Zero Check
      if ((trans.sel == 2'b10 || trans.sel == 2'b11) && trans.OUT[size] !== 1'b0) begin
        $error("[SCOREBOARD FAIL - LOGIC MSB] Logic operation MSB is non-zero: OUT[16]=%0b", trans.OUT[size]);
        fail_count++;
        continue;
      end

      // 3. Functional Value Comparison
      if ((trans.OUT === expected_OUT) && 
          (trans.Arith === expected_Arith) && 
          (trans.Logic === expected_Logic)) begin
        $display("[SCOREBOARD PASS] Trans #%0d | A=%0d B=%0d sel=2'b%0b | Actual: OUT=%0d Arith=%0b Logic=%0b",
                 no_transactions, trans.A, trans.B, trans.sel, trans.OUT, trans.Arith, trans.Logic);
        pass_count++;
      end else begin
        $error("[SCOREBOARD FAIL] Trans #%0d | A=%0d B=%0d sel=2'b%0b | Expected: OUT=%0d Arith=%0b Logic=%0b | Actual: OUT=%0d Arith=%0b Logic=%0b",
               no_transactions, trans.A, trans.B, trans.sel, expected_OUT, expected_Arith, expected_Logic, trans.OUT, trans.Arith, trans.Logic);
        fail_count++;
      end
    end
  endtask
endclass

`endif
