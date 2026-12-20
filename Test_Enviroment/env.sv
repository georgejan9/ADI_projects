// Environment Class connecting Agent, Scoreboard, and Functional Coverage
`ifndef ENV_SV
`define ENV_SV

`include "transaction.sv"
`include "agent.sv"
`include "scoreboard.sv"
`include "alu_interface.sv"

class environment #(parameter size = 16);
  // Components
  agent      #(size) agt;
  scoreboard #(size) scb;

  // Interconnect Mailbox (Monitor to Scoreboard)
  mailbox #(transaction #(size)) mon2scb;

  // Virtual interface handle
  virtual alu_interface #(size) vif;

  // Completion Event
  event ended;

  // Constructor
  function new(virtual alu_interface #(size) vif);
    this.vif = vif;

    // Create Mailbox
    mon2scb = new();

    // Create Agent & Scoreboard
    agt = new(vif, mon2scb, ended);
    scb = new(mon2scb);
  endfunction

  // Pre-test setup
  task pre_test();
    $display("[%0t] [ENV] Pre-Test Started", $time);
  endtask

  // Scenario 7 helper: inject async reset mid-test
  task scenario_async_reset_injection();
    #500; // Allow several operations to run
    agt.driv.drive_async_reset_pulse();
    #800;
    agt.driv.drive_async_reset_pulse();
  endtask

  // Core test execution task
  task test();
    fork
      agt.run();
      scb.main();
      scenario_async_reset_injection();
    join_none
  endtask

  // Post-test cleanup and report generation
  task post_test();
    wait(ended.triggered);
    wait(scb.no_transactions >= 190);
    #100;
    $display("\n==================================================");
    $display("                SIMULATION REPORT                 ");
    $display("==================================================");
    $display(" Total Transactions Tested : %0d", scb.no_transactions);
    $display(" Total Passed              : %0d", scb.pass_count);
    $display(" Total Failed              : %0d", scb.fail_count);
    $display(" Functional Coverage       : %0.2f%%", scb.cov.get_coverage());
    $display("==================================================\n");
  endtask

  // Combined run task
  task run();
    pre_test();
    test();
    post_test();
    $finish;
  endtask
endclass

`endif
