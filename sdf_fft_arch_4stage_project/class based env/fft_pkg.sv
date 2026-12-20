//=====================================================================
// fft_pkg.sv
//
// Shared package for the SDF FFT class-based verification environment.
// Contains type definitions, parameters, and utility functions used
// across all testbench components.
//=====================================================================
package fft_pkg;

    // ================================================================
    // DUT parameters  (must match sdf_fft_top default parameters)
    // ================================================================
    parameter int N      = 16;
    parameter int LOG2N  = $clog2(N);
    parameter int X_INT  = 2;
    parameter int X_FRAC = 8;
    parameter int Y_INT  = 4;
    parameter int Y_FRAC = 7;

    parameter int X_WL = X_INT + X_FRAC + 1;   // 11 bits
    parameter int Y_WL = Y_INT + Y_FRAC + 1;   // 12 bits

    // Pipeline latency: N-1 (pipeline fill) + 1 (reg file write delay)
    parameter int LATENCY = N;

    // ================================================================
    // Transaction: one complete FFT frame (N input + N expected output)
    // ================================================================
    class fft_transaction;
        int          seed_id;
        real         x_re   [N];    // input  real parts  (double)
        real         x_im   [N];    // input  imag parts  (double)
        real         y_re   [N];    // expected output real parts (fixed-point value as double)
        real         y_im   [N];    // expected output imag parts (fixed-point value as double)

        function fft_transaction copy();
            copy = new();
            copy.seed_id = this.seed_id;
            copy.x_re    = this.x_re;
            copy.x_im    = this.x_im;
            copy.y_re    = this.y_re;
            copy.y_im    = this.y_im;
        endfunction
    endclass

    // ================================================================
    // Result: captured DUT output for one frame
    // ================================================================
    class fft_result;
        int          seed_id;
        logic signed [Y_WL-1:0] dout_re [N];
        logic signed [Y_WL-1:0] dout_im [N];
    endclass

    // ================================================================
    // Fixed-point conversion utilities
    // ================================================================

    // Convert real to signed fixed-point (round to nearest, saturate)
    function automatic logic signed [X_WL-1:0] real_to_x(input real val);
        real    scaled;
        integer ival;
        integer max_pos =  (1 <<< (X_WL - 1)) - 1;
        integer min_neg = -(1 <<< (X_WL - 1));
        scaled = val * (2.0 ** X_FRAC);
        if (scaled >= 0.0)
            ival = $rtoi(scaled + 0.5);
        else
            ival = $rtoi(scaled - 0.5);
        // saturate
        if (ival > max_pos) ival = max_pos;
        if (ival < min_neg) ival = min_neg;
        return X_WL'(signed'(ival));
    endfunction

    // Convert Y-format fixed-point back to real
    function automatic real y_to_real(input logic signed [Y_WL-1:0] val);
        return real'(val) / (2.0 ** Y_FRAC);
    endfunction

    // ================================================================
    // Class-based verification components
    // ================================================================
    `include "fft_stimulus.sv"
    `include "fft_driver.sv"
    `include "fft_monitor.sv"
    `include "fft_scoreboard.sv"
    `include "fft_env.sv"

endpackage
