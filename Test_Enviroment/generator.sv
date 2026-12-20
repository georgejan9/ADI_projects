// Generator Class supporting all 8 Verification Plan Test Scenarios
`ifndef GENERATOR_SV
`define GENERATOR_SV

`include "transaction.sv"

class generator #(parameter size = 16);
  // Transaction object
  rand transaction #(size) trans;

  // Mailbox to Driver (gen2driv)
  mailbox #(transaction #(size)) gen2driv;

  // Event to notify completion of generation
  event ended;

  // Constructor
  function new(mailbox #(transaction #(size)) gen2driv, event ended);
    this.gen2driv = gen2driv;
    this.ended    = ended;
  endfunction

  // Helper method to generate a constrained scenario
  task generate_scenario(scenario_t sc, int count);
    $display("\n==================================================");
    $display(" Launching Scenario: %s (%0d items)", sc.name(), count);
    $display("==================================================");
    repeat (count) begin
      trans = new();
      if (!trans.randomize() with { scenario == sc; }) begin
        $error("[GENERATOR] Randomization Failed for scenario %s", sc.name());
      end
      gen2driv.put(trans.copy());
    end
  endtask

  // Scenario 6: Sel toggling back-to-back
  task scenario_sel_toggle(int count);
    bit [1:0] sel_seq[$] = '{2'b00, 2'b01, 2'b10, 2'b11, 2'b01, 2'b00, 2'b11, 2'b10, 2'b00, 2'b11, 2'b01, 2'b10, 2'b00, 2'b01, 2'b10, 2'b11, 2'b10, 2'b01, 2'b11, 2'b00};
    $display("\n==================================================");
    $display(" Launching Scenario: SEL_TOGGLE (Transitions test)");
    $display("==================================================");
    foreach (sel_seq[i]) begin
      trans = new();
      assert(trans.randomize() with { scenario == SEL_TOGGLE; sel == sel_seq[i]; });
      gen2driv.put(trans.copy());
    end
  endtask

  // Scenario 5: Overflow and Underflow corner sequence
  task scenario_overflow_underflow(int count);
    $display("\n==================================================");
    $display(" Launching Scenario: OVERFLOW_UNDERFLOW_CORNERS");
    $display("==================================================");
    repeat (count/2) begin
      trans = new();
      assert(trans.randomize() with { scenario == OVERFLOW_CORNER; });
      gen2driv.put(trans.copy());
    end
    repeat (count/2) begin
      trans = new();
      assert(trans.randomize() with { scenario == UNDERFLOW_CORNER; });
      gen2driv.put(trans.copy());
    end
  endtask

  // Main task running all scenarios
  task main();
    // Scenario 1: Addition sequence
    generate_scenario(ADD_OP, 20);

    // Scenario 2: Subtraction sequence
    generate_scenario(SUB_OP, 20);

    // Scenario 3: ANDing sequence
    generate_scenario(AND_OP, 20);

    // Scenario 4: ORing sequence
    generate_scenario(OR_OP, 20);

    // Scenario 5: Overflow/Underflow corner cases
    scenario_overflow_underflow(20);

    // Scenario 6: Sel toggling sequence
    scenario_sel_toggle(20);

    // Scenario 8: Mixed random & Corner Values sequence
    generate_scenario(CORNER_VALS, 20);
    generate_scenario(FULLY_RANDOM, 50);

    -> ended;
  endtask
endclass

`endif
