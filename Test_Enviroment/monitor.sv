// Monitor Class sampling signals from Interface and putting them into Mailbox for Scoreboard
`ifndef MONITOR_SV
`define MONITOR_SV

`include "transaction.sv"
`include "alu_interface.sv"

class monitor #(parameter size = 16);
  // Virtual interface handle
  virtual alu_interface #(size) vif;

  // Mailbox handle to Scoreboard (mon2scb)
  mailbox #(transaction #(size)) mon2scb;

  // Transaction count
  int no_transactions;

  // Constructor
  function new(virtual alu_interface #(size) vif, mailbox #(transaction #(size)) mon2scb);
    this.vif     = vif;
    this.mon2scb = mon2scb;
  endfunction

  // Main task to monitor interface
  task main();
    logic signed [size-1:0] prev_A;
    logic signed [size-1:0] prev_B;
    logic        [1:0]      prev_sel;

    // Wait until reset is released
    wait(vif.effective_rst);
    
    // Cycle 1: Driver drives initial transaction at clock posedge
    @(vif.cb_monitor);
    
    // Cycle 2: Monitor captures driven inputs (DUT evaluates during cycle 2)
    @(vif.cb_monitor);
    prev_A   = vif.cb_monitor.A;
    prev_B   = vif.cb_monitor.B;
    prev_sel = vif.cb_monitor.sel;

    forever begin
      transaction #(size) trans;
      trans = new();

      // Cycle 3+: Registered outputs for (prev_A, prev_B, prev_sel) are now present on OUT/Arith/Logic
      @(vif.cb_monitor);
      trans.A     = prev_A;
      trans.B     = prev_B;
      trans.sel   = prev_sel;
      trans.OUT   = vif.cb_monitor.OUT;
      trans.Arith = vif.cb_monitor.Arith;
      trans.Logic = vif.cb_monitor.Logic;
      trans.rst   = vif.cb_monitor.effective_rst;

      // Pipeline next input pair
      prev_A   = vif.cb_monitor.A;
      prev_B   = vif.cb_monitor.B;
      prev_sel = vif.cb_monitor.sel;

      $display("[%0t] [MONITOR] Sampled Transaction #%0d from Interface", $time, no_transactions + 1);
      trans.display("MONITOR");
      mon2scb.put(trans);
      no_transactions++;
    end
  endtask
endclass

`endif
