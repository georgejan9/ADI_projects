// Agent Class containing Generator, Driver, and Monitor
`ifndef AGENT_SV
`define AGENT_SV

`include "transaction.sv"
`include "generator.sv"
`include "driver.sv"
`include "monitor.sv"
`include "alu_interface.sv"

class agent #(parameter size = 16);
  // Component instances
  generator #(size) gen;
  driver    #(size) driv;
  monitor   #(size) mon;

  // Internal Mailbox (generator to driver) as shown in architecture diagram
  mailbox #(transaction #(size)) gen2driv;

  // Virtual interface handle
  virtual alu_interface #(size) vif;

  // Event handle passed from top environment
  event ended;

  // Constructor
  function new(virtual alu_interface #(size) vif, mailbox #(transaction #(size)) mon2scb, event ended);
    this.vif   = vif;
    this.ended = ended;

    // Instantiate Mailbox
    gen2driv = new();

    // Instantiate Agent sub-components
    gen  = new(gen2driv, ended);
    driv = new(vif, gen2driv);
    mon  = new(vif, mon2scb);
  endfunction

  // Run task to execute sub-components concurrently
  task run();
    driv.reset();
    fork
      gen.main();
      driv.main();
      mon.main();
    join_none
  endtask
endclass

`endif
