//=====================================================================
// sdf_fft_top.sv
//
// Complete radix-2 SDF (Single-path Delay Feedback) FFT.
// Fully generic — parameterized by:
//   • N             — FFT size (any power of 2, >= 4)
//   • X_INT/X_FRAC  — input fixed-point format
//   • Y_INT/Y_FRAC  — output fixed-point format
//   • REG_INT/FRAC[] — per-stage register formats  (from sdf_fft16_types.m)
//   • TW_INT/FRAC[]  — per-stage twiddle formats
//
// Architecture (from the MATLAB reference sdf_fft16_core.m):
//
//   din ──► [Stage 1] ──► [Stage 2] ──► … ──► [Stage LOG2N] ──► bit-reverse reorder ──► dout[]
//            delay=N/2     delay=N/4             delay=1           register file
//            + twiddle     + twiddle             no twiddle        N entries
//
// Each sdf_stage contains: shift register, butterfly, twiddle ROM +
// complex multiplier, stage controller, and routing muxes.
//
// Output register file:
//   Samples exit the last stage in bit-reversed frequency order.
//   A counter with bit-reversed addressing writes each sample to its
//   natural-order position in the register file, matching MATLAB's
//       addr = local_bitrev(outCount, log2(N));
//       mem(addr+1) = cast_(stageIn, T.y);
//
//   dout_valid pulses HIGH for one clock when all N samples have been
//   written and the register file holds one complete FFT frame in
//   natural frequency order.
//
// Latency: N-1 clocks for the pipeline to fill + N clocks for the
//   output register file to collect all samples = 2N-1 clocks total
//   from the first input sample to the first valid output frame.
//   After that, a new frame completes every N clocks.
//=====================================================================
module sdf_fft_top #(
    parameter int N         = 16,
    parameter int LOG2N     = $clog2(N),

    // ---- Input format (T.x) ----
    parameter int X_INT     = 2,     // fi(0,true, 3+8, 8) → INT=2 excl. sign
    parameter int X_FRAC    = 8,

    // ---- Output format (T.y) ----
    parameter int Y_INT     = 4,     // fi(0,true, 5+7, 7) → INT=4 excl. sign
    parameter int Y_FRAC    = 7,

    // ---- Per-stage register format  (T.reg1 … T.reg4 for N=16) ----
    //   Index 0 = stage 1, index LOG2N-1 = last stage
    parameter int REG_INT  [0:LOG2N-1] = '{3, 3, 4, 4},
    parameter int REG_FRAC [0:LOG2N-1] = '{8, 8, 8, 7},

    // ---- Per-stage twiddle format  (T.mult1 … T.mult3 for N=16) ----
    //   Last entry (index LOG2N-1) is unused — last stage has no twiddle.
    parameter int TW_INT   [0:LOG2N-1] = '{1, 1, 1, 0},
    parameter int TW_FRAC  [0:LOG2N-1] = '{8, 8, 1, 0}
) (
    input  logic                         clk,
    input  logic                         rst_n,
    input  logic                         en,        // process one sample per clock

    // ---- Serial input (one complex sample per clock) ----
    input  logic signed [X_INT+X_FRAC:0] din_re,
    input  logic signed [X_INT+X_FRAC:0] din_im,

    // ---- Parallel output (N samples, natural frequency order) ----
    output logic signed [Y_INT+Y_FRAC:0] dout_re [0:N-1],
    output logic signed [Y_INT+Y_FRAC:0] dout_im [0:N-1],

    // ---- Valid pulse (high for 1 clock when register file is complete) ----
    output logic                         dout_valid
);

    // ================================================================
    // Derived constants
    // ================================================================
    localparam int X_WL = X_INT + X_FRAC + 1;
    localparam int Y_WL = Y_INT + Y_FRAC + 1;

    // Compute MAX_WL — the widest word length across all stages
    function automatic int compute_max_wl();
        int m = X_WL;
        for (int i = 0; i < LOG2N; i++) begin
            int w = REG_INT[i] + REG_FRAC[i] + 1;
            if (w > m) m = w;
        end
        if (Y_WL > m) m = Y_WL;
        return m;
    endfunction

    localparam int MAX_WL = compute_max_wl();

    // ================================================================
    // Inter-stage pipeline bus  (MAX_WL wide, sign-extended)
    //   pipe[0]       = input  (sign-extended din)
    //   pipe[LOG2N]   = output of last stage
    // ================================================================
    wire signed [MAX_WL-1:0] pipe_re [0:LOG2N];
    wire signed [MAX_WL-1:0] pipe_im [0:LOG2N];

    // Sign-extend input to MAX_WL
    generate
        if (MAX_WL > X_WL) begin : gen_in_sext
            assign pipe_re[0] = {{(MAX_WL - X_WL){din_re[X_WL-1]}}, din_re};
            assign pipe_im[0] = {{(MAX_WL - X_WL){din_im[X_WL-1]}}, din_im};
        end else begin : gen_in_pass
            assign pipe_re[0] = din_re;
            assign pipe_im[0] = din_im;
        end
    endgenerate

    // ================================================================
    // Generate LOG2N SDF stages
    // ================================================================
    genvar s;
    generate
        for (s = 0; s < LOG2N; s = s + 1) begin : gen_stage
            // Previous stage's output format = this stage's input format
            localparam int SAFE_IDX  = (s > 0) ? s - 1 : 0;
            localparam int S_IN_INT  = (s == 0) ? X_INT  : REG_INT[SAFE_IDX];
            localparam int S_IN_FRAC = (s == 0) ? X_FRAC : REG_FRAC[SAFE_IDX];

            sdf_stage #(
                .N          (N),
                .STAGE_NUM  (s + 1),
                .MAX_WL     (MAX_WL),
                .IN_INT     (S_IN_INT),
                .IN_FRAC    (S_IN_FRAC),
                .REG_INT    (REG_INT[s]),
                .REG_FRAC   (REG_FRAC[s]),
                .TW_INT     (TW_INT[s]),
                .TW_FRAC    (TW_FRAC[s]),
                .HAS_TWIDDLE(s < LOG2N - 1 ? 1 : 0)
            ) u_stage (
                .clk    (clk),
                .rst_n  (rst_n),
                .en     (en),
                .din_re (pipe_re[s]),
                .din_im (pipe_im[s]),
                .dout_re(pipe_re[s + 1]),
                .dout_im(pipe_im[s + 1])
            );
        end
    endgenerate

    // ================================================================
    // Cast last-stage output to Y format
    //   MATLAB:  mem(addr+1) = cast_(stageIn, T.y)
    // ================================================================
    localparam int LAST_REG_WL   = REG_INT[LOG2N-1] + REG_FRAC[LOG2N-1] + 1;
    localparam int LAST_REG_FRAC = REG_FRAC[LOG2N-1];

    wire signed [LAST_REG_WL-1:0] last_out_re = pipe_re[LOG2N][LAST_REG_WL-1:0];
    wire signed [LAST_REG_WL-1:0] last_out_im = pipe_im[LOG2N][LAST_REG_WL-1:0];

    wire signed [Y_WL-1:0] y_re, y_im;

    fixed_round_sat #(
        .IN_WL  (LAST_REG_WL),   .IN_FRAC (LAST_REG_FRAC),
        .OUT_WL (Y_WL),          .OUT_FRAC(Y_FRAC)
    ) u_y_cast_re (.in(last_out_re), .out(y_re));

    fixed_round_sat #(
        .IN_WL  (LAST_REG_WL),   .IN_FRAC (LAST_REG_FRAC),
        .OUT_WL (Y_WL),          .OUT_FRAC(Y_FRAC)
    ) u_y_cast_im (.in(last_out_im), .out(y_im));

    // ================================================================
    // Bit-reverse function for output reordering
    //   MATLAB:  addr = local_bitrev(outCount, log2(N))
    // ================================================================
    function automatic [LOG2N-1:0] bit_reverse(input [LOG2N-1:0] val);
        for (int i = 0; i < LOG2N; i++)
            bit_reverse[i] = val[LOG2N - 1 - i];
    endfunction

    // ================================================================
    // Pipeline startup latency counter
    //   The pipeline needs N-1 clocks to fill (sum of all shift
    //   register depths: N/2 + N/4 + … + 1 = N-1).
    //   After that, one valid output emerges every clock.
    // ================================================================
    logic [$clog2(N)-1:0] startup_cnt;
    logic                 active;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            startup_cnt <= '0;
            active      <= 1'b0;
        end else if (en && !active) begin
            if (startup_cnt == $clog2(N)'(N - 2))
                active <= 1'b1;
            else
                startup_cnt <= startup_cnt + 1'b1;
        end
    end

    // ================================================================
    // Output register file  (N entries, natural frequency order)
    //   Samples arrive serially from the last stage in bit-reversed
    //   order.  The counter out_cnt (0 … N-1) tracks the serial
    //   position; bit_reverse(out_cnt) gives the natural-order address.
    //
    //   The output ports dout_re/dout_im ARE the register file — no
    //   extra copy needed.
    // ================================================================
    logic [LOG2N-1:0] out_cnt;
    wire  [LOG2N-1:0] wr_addr = bit_reverse(out_cnt);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_cnt <= '0;
            for (int i = 0; i < N; i++) begin
                dout_re[i] <= '0;
                dout_im[i] <= '0;
            end
        end else if (en && active) begin
            dout_re[wr_addr] <= y_re;
            dout_im[wr_addr] <= y_im;
            out_cnt          <= out_cnt + 1'b1;   // wraps at N
        end
    end

    // ================================================================
    // Valid generation
    //   Pulses HIGH for exactly one clock when the last sample of a
    //   frame (out_cnt == N-1) has just been written to the register
    //   file.  The complete frame is available on dout_re/dout_im
    //   during this clock cycle.
    // ================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            dout_valid <= 1'b0;
        else
            dout_valid <= en && active && (out_cnt == {LOG2N{1'b1}});
    end

endmodule
