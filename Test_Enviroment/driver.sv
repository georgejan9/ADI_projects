// Driver Class fetching transactions and supporting async reset injection mid-operation
`ifndef DRIVER_SV
`define DRIVER_SV

`include "transaction.sv"
`include "alu_interface.sv"

class driver #(parameter size = 16);
  // Count driven transactions
  int no_transactions;

  // Virtual interface handle
  virtual alu_interface #(size) vif;

  // Mailbox handle from generator
  mailbox #(transaction #(size)) gen2driv;

  // Constructor
  function new(virtual alu_interface #(size) vif, mailbox #(transaction #(size)) gen2driv);
    this.vif      = vif;
    this.gen2driv = gen2driv;
  endfunction

  // Reset Task
  task reset();
    $display("[%0t] [DRIVER] Reset Started", $time);
    vif.cb_driver.A   <= '0;
    vif.cb_driver.B   <= '0;
    vif.cb_driver.sel <= '0;
    wait(vif.effective_rst);
    $display("[%0t] [DRIVER] Reset Ended", $time);
  endtask

  // Scenario 7: Async reset pulse mid-operation
  task drive_async_reset_pulse();
    #3; // Unaligned to posedge clock
    $display("[%0t] [DRIVER] Asserting Asynchronous Reset Mid-Operation!", $time);
    vif.rst_n_driver <= 0;
    #12; // Hold reset active for 12ns
    vif.rst_n_driver <= 1;
    $display("[%0t] [DRIVER] De-asserted Asynchronous Reset", $time);
  endtask

  // Main task to drive transactions
  task main();
    forever begin
      transaction #(size) trans;
      gen2driv.get(trans);
      @(vif.cb_driver);
      vif.cb_driver.A   <= trans.A;
      vif.cb_driver.B   <= trans.B;
      vif.cb_driver.sel <= trans.sel;
      $display("[%0t] [DRIVER] Driven Transaction #%0d to Interface", $time, no_transactions + 1);
      trans.display("DRIVER");
      no_transactions++;
    end
  endtask
endclass

`endif
