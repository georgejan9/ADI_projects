//=====================================================================
// fft_tb_top.sv
//
// Top-level testbench module for the class-based verification environment.
// Instantiates the DUT (sdf_fft_top), interface (fft_if), and launches
// the verification environment (fft_env).
//
// Compatible with Questa Sim and ModelSim.
//
// Usage:
//   vsim -do run_sim.do
//   vsim -c fft_tb_top +STIM_FILE="../matlab files/sdf_fft16_fixed_io.txt" -do "run -all; quit -f"
//=====================================================================
`timescale 1ns / 1ps

module fft_tb_top;
    import fft_pkg::*;

    // ================================================================
    // Clock and Reset Signals
    // ================================================================
    logic clk   = 0;
    logic rst_n = 0;

    localparam int CLK_PERIOD = 10; // 100 MHz clock (10 ns period)

    always #(CLK_PERIOD / 2) clk = ~clk;

    // ================================================================
    // Interface Instantiation
    // ================================================================
    fft_if #(
        .N     (N),
        .X_INT (X_INT),  .X_FRAC(X_FRAC),
        .Y_INT (Y_INT),  .Y_FRAC(Y_FRAC)
    ) dut_if (
        .clk  (clk),
        .rst_n(rst_n)
    );

    // ================================================================
    // DUT Instantiation
    // ================================================================
    sdf_fft_top #(
        .N     (N),
        .X_INT (X_INT),  .X_FRAC(X_FRAC),
        .Y_INT (Y_INT),  .Y_FRAC(Y_FRAC)
    ) u_dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .en        (dut_if.en),
        .din_re    (dut_if.din_re),
        .din_im    (dut_if.din_im),
        .dout_re   (dut_if.dout_re),
        .dout_im   (dut_if.dout_im),
        .dout_valid(dut_if.dout_valid)
    );

    // ================================================================
    // Environment Instantiation & Execution
    // ================================================================
    fft_env env;
    string  stim_file  = "../matlab files/sdf_fft16_fixed_io.txt";
    int     num_frames = 0;

    initial begin
        // Check for plusargs
        if ($value$plusargs("STIM_FILE=%s", stim_file)) begin
            $display("[TB_TOP] STIM_FILE overridden: %s", stim_file);
        end
        if ($value$plusargs("NUM_FRAMES=%d", num_frames)) begin
            $display("[TB_TOP] NUM_FRAMES overridden: %0d", num_frames);
        end

        // Initialize inputs
        dut_if.en     = 1'b0;
        dut_if.din_re = '0;
        dut_if.din_im = '0;

        // Reset pulse
        rst_n = 1'b0;
        repeat (5) @(posedge clk);
        #(CLK_PERIOD / 4);
        rst_n = 1'b1;
        $display("[TB_TOP] Reset de-asserted at time %0t", $time);

        // Construct & run the verification environment
        env = new(dut_if);
        env.run(stim_file, num_frames);

        // Simulation complete
        $display("[TB_TOP] Verification finished successfully at time %0t", $time);
        $finish;
    end

endmodule
