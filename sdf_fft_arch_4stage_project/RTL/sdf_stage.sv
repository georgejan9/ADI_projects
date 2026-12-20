//=====================================================================
// sdf_stage.sv
//
// Generic single stage of a radix-2 SDF (Single-path Delay Feedback)
// FFT pipeline.  Parameterized by FFT size, stage number, and
// independent fixed-point formats for input, internal registers, and
// twiddle factors — so ONE module covers every stage of any
// power-of-2 SDF FFT.
//
// Architecture (matches sdf_fft16_core.m exactly):
//
//  ┌──────────────────────────────────────────────────────────────┐
//  │                                                              │
//  │     ┌────────────────────┐                                   │
//  │     │  Shift Register    │                                   │
//  │     │  (depth = DELAY)   │                                   │
//  │  ┌──┤ in           out ├──── sr_out ──┬────────────┐        │
//  │  │  └────────────────────┘            │            │        │
//  │  │                                    │            │        │
//  │  │  sr_wr_mux                    ┌────┴────┐  ┌────┴──┐     │
//  │  │   bf_sel=0: din_q             │Butterfly│  │Twiddle│     │
//  │  │   bf_sel=1: diff              │ A=sr_out│  │ × ROM │     │
//  │  └───────────────────            │ B=din_r │  │       │     │
//  │                                  │ sum/diff│  │tw_out │     │
//  │  din ──┬──► [cast] ──► din_q     └────┬────┘  └───┬───┘     │
//  │        │                              │           │         │
//  │        └── din_raw ──► B (butterfly)  │           │         │
//  │                                       │           │         │
//  │  out_mux                              │           │         │
//  │   bf_sel=0: tw_out  (or sr_out) ──────┘           │         │
//  │   bf_sel=1: sum  ──────────────────────────────► dout       │
//  └──────────────────────────────────────────────────────────────┘
//
// LOAD phase (bf_sel=0):
//   • Shift register reads sr_out (delayed sample from DELAY clocks ago)
//   • Shift register writes din_q (new input, cast to REG format)
//   • Stage output = sr_out × twiddle  (or just sr_out for last stage)
//
// BUTTERFLY phase (bf_sel=1):
//   • Butterfly A = sr_out (REG format), B = din_raw (IN format)
//     Computes sum/diff at full precision, then casts to REG format.
//     This matches MATLAB:  cast_(old + stageIn, T.regN)
//     where stageIn is NOT pre-cast — the add is at full precision.
//   • Shift register writes diff (feedback, already in REG format)
//   • Stage output = sum
//
// All inter-stage wires use a common MAX_WL width.  The stage
// extracts IN_WL bits from the input, works at REG_WL internally,
// and sign-extends the output back to MAX_WL.
//=====================================================================
module sdf_stage #(
    parameter int N           = 16,    // FFT size (power of 2)
    parameter int STAGE_NUM   = 1,     // 1-based stage index
    parameter int MAX_WL      = 14,    // common wire width for inter-stage bus
    parameter int IN_INT      = 2,     // input integer bits  (excl. sign)
    parameter int IN_FRAC     = 8,     // input fraction bits
    parameter int REG_INT     = 3,     // register integer bits (excl. sign)
    parameter int REG_FRAC    = 8,     // register fraction bits
    parameter int TW_INT      = 1,     // twiddle integer bits (excl. sign)
    parameter int TW_FRAC     = 8,     // twiddle fraction bits
    parameter int HAS_TWIDDLE = 1      // 1 = multiply by twiddle, 0 = passthrough
) (
    input  logic                     clk,
    input  logic                     rst_n,
    input  logic                     en,
    input  logic signed [MAX_WL-1:0] din_re,
    input  logic signed [MAX_WL-1:0] din_im,
    output logic signed [MAX_WL-1:0] dout_re,
    output logic signed [MAX_WL-1:0] dout_im
);

    // ================================================================
    // Derived constants
    // ================================================================
    localparam int IN_WL   = IN_INT  + IN_FRAC  + 1;
    localparam int REG_WL  = REG_INT + REG_FRAC + 1;
    localparam int TW_WL   = TW_INT  + TW_FRAC  + 1;
    localparam int DELAY   = N / (1 << STAGE_NUM);
    localparam int ADDR_W  = $clog2(N / 2);

    // Butterfly input width: the wider of IN and REG formats,
    // so both operands can be aligned to a common format.
    localparam int BF_INT  = (IN_INT  > REG_INT)  ? IN_INT  : REG_INT;
    localparam int BF_FRAC = (IN_FRAC > REG_FRAC) ? IN_FRAC : REG_FRAC;
    localparam int BF_WL   = BF_INT + BF_FRAC + 1;

    // ================================================================
    // 1.  Extract input from MAX_WL-wide bus
    // ================================================================
    wire signed [IN_WL-1:0]  din_raw_re = din_re[IN_WL-1:0];
    wire signed [IN_WL-1:0]  din_raw_im = din_im[IN_WL-1:0];

    // ================================================================
    // 1a. Cast input to REG format — used ONLY for shift register writes
    //     during LOAD phase.
    //     Matches MATLAB:  reg = [reg(2:end), cast_(stageIn, T.regN)]
    // ================================================================
    wire signed [REG_WL-1:0] din_q_re, din_q_im;

    fixed_round_sat #(
        .IN_WL(IN_WL), .IN_FRAC(IN_FRAC),
        .OUT_WL(REG_WL), .OUT_FRAC(REG_FRAC)
    ) u_in_cast_re (.in(din_raw_re), .out(din_q_re));

    fixed_round_sat #(
        .IN_WL(IN_WL), .IN_FRAC(IN_FRAC),
        .OUT_WL(REG_WL), .OUT_FRAC(REG_FRAC)
    ) u_in_cast_im (.in(din_raw_im), .out(din_q_im));

    // ================================================================
    // 2.  Stage controller — generates bf_sel and twiddle ROM address
    // ================================================================
    wire                 bf_sel;
    wire [ADDR_W-1:0]   tw_addr;

    sdf_stage_ctrl #(
        .N        (N),
        .STAGE_NUM(STAGE_NUM)
    ) u_ctrl (
        .clk    (clk),
        .rst_n  (rst_n),
        .en     (en),
        .bf_sel (bf_sel),
        .tw_addr(tw_addr)
    );

    // ================================================================
    // 3.  Shift register  (delay line, depth = DELAY)
    //     MATLAB: reg = [reg(2:end), new_value]   (shift left, push right)
    //     Read from index 0 (head), write at index DELAY-1 (tail).
    //     Stores data in REG format.
    // ================================================================
    logic signed [REG_WL-1:0] sr_re [0:DELAY-1];
    logic signed [REG_WL-1:0] sr_im [0:DELAY-1];

    wire signed [REG_WL-1:0] sr_out_re = sr_re[0];
    wire signed [REG_WL-1:0] sr_out_im = sr_im[0];

    wire signed [REG_WL-1:0] sr_wr_re, sr_wr_im;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int i = 0; i < DELAY; i++) begin
                sr_re[i] <= '0;
                sr_im[i] <= '0;
            end
        end else if (en) begin
            for (int i = 0; i < DELAY - 1; i++) begin
                sr_re[i] <= sr_re[i + 1];
                sr_im[i] <= sr_im[i + 1];
            end
            sr_re[DELAY-1] <= sr_wr_re;
            sr_im[DELAY-1] <= sr_wr_im;
        end
    end

    // ================================================================
    // 4.  Widen both butterfly operands to a common format (BF)
    //     so the add/sub is at full precision before requantizing
    //     to REG format — matches MATLAB: cast_(old + stageIn, T.regN)
    //     where old is REG format and stageIn is IN format.
    // ================================================================
    wire signed [BF_WL-1:0] bf_a_re, bf_a_im;  // sr_out widened
    wire signed [BF_WL-1:0] bf_b_re, bf_b_im;  // din_raw widened

    // Widen sr_out (REG format → BF format)  — lossless sign/zero extension
    fixed_round_sat #(
        .IN_WL(REG_WL), .IN_FRAC(REG_FRAC),
        .OUT_WL(BF_WL),  .OUT_FRAC(BF_FRAC)
    ) u_widen_a_re (.in(sr_out_re), .out(bf_a_re));

    fixed_round_sat #(
        .IN_WL(REG_WL), .IN_FRAC(REG_FRAC),
        .OUT_WL(BF_WL),  .OUT_FRAC(BF_FRAC)
    ) u_widen_a_im (.in(sr_out_im), .out(bf_a_im));

    // Widen din_raw (IN format → BF format)  — lossless sign/zero extension
    fixed_round_sat #(
        .IN_WL(IN_WL),  .IN_FRAC(IN_FRAC),
        .OUT_WL(BF_WL),  .OUT_FRAC(BF_FRAC)
    ) u_widen_b_re (.in(din_raw_re), .out(bf_b_re));

    fixed_round_sat #(
        .IN_WL(IN_WL),  .IN_FRAC(IN_FRAC),
        .OUT_WL(BF_WL),  .OUT_FRAC(BF_FRAC)
    ) u_widen_b_im (.in(din_raw_im), .out(bf_b_im));

    // ================================================================
    // 5.  Butterfly  (A = sr_out, B = din_raw  →  sum, diff)
    //     Both operands are widened to BF format (common alignment).
    //     Output is requantized to REG format.
    //     MATLAB:  sumv  = cast_(old + stageIn, T.regN)
    //              diffv = cast_(old - stageIn, T.regN)
    //     where old is T.regN and stageIn is the previous stage's
    //     format — the add happens at full precision, then cast.
    // ================================================================
    wire signed [REG_WL-1:0] sum_re,  sum_im;
    wire signed [REG_WL-1:0] diff_re, diff_im;

    generic_butterfly #(
        .IN_INT  (BF_INT),   .IN_FRAC (BF_FRAC),
        .OUT_INT (REG_INT),  .OUT_FRAC(REG_FRAC)
    ) u_bf (
        .a_re   (bf_a_re),  .a_im   (bf_a_im),
        .b_re   (bf_b_re),  .b_im   (bf_b_im),
        .sum_re (sum_re),    .sum_im (sum_im),
        .diff_re(diff_re),   .diff_im(diff_im)
    );

    // ================================================================
    // 5.  Twiddle multiply  (sr_out × W, used during LOAD phase)
    //     MATLAB:  w   = cast_(exp(-j*2*pi*k/N), T.multN)
    //              out = cast_(pre * w, T.regN)
    //     Last stage (HAS_TWIDDLE=0) passes sr_out through directly.
    // ================================================================
    wire signed [REG_WL-1:0] tw_out_re, tw_out_im;

    generate
        if (HAS_TWIDDLE) begin : gen_tw
            wire signed [TW_WL-1:0] tw_re, tw_im;

            twiddle_rom #(
                .N      (N),
                .TW_INT (TW_INT),
                .TW_FRAC(TW_FRAC)
            ) u_rom (
                .addr (tw_addr),
                .tw_re(tw_re),
                .tw_im(tw_im)
            );

            generic_cmult #(
                .A_INT  (REG_INT),  .A_FRAC (REG_FRAC),
                .B_INT  (TW_INT),   .B_FRAC (TW_FRAC),
                .OUT_INT(REG_INT),  .OUT_FRAC(REG_FRAC)
            ) u_mul (
                .a_re(sr_out_re), .a_im(sr_out_im),
                .b_re(tw_re),     .b_im(tw_im),
                .p_re(tw_out_re), .p_im(tw_out_im)
            );
        end else begin : gen_no_tw
            // Last stage: pure passthrough during LOAD phase
            assign tw_out_re = sr_out_re;
            assign tw_out_im = sr_out_im;
        end
    endgenerate

    // ================================================================
    // 6.  Shift-register write mux
    //     LOAD      (bf_sel=0): push new input (cast to REG format)
    //     BUTTERFLY (bf_sel=1): push diff (feedback, already REG format)
    // ================================================================
    assign sr_wr_re = bf_sel ? diff_re : din_q_re;
    assign sr_wr_im = bf_sel ? diff_im : din_q_im;

    // ================================================================
    // 7.  Stage output mux
    //     LOAD      (bf_sel=0): twiddle-multiplied delayed sample
    //     BUTTERFLY (bf_sel=1): sum
    // ================================================================
    wire signed [REG_WL-1:0] result_re = bf_sel ? sum_re : tw_out_re;
    wire signed [REG_WL-1:0] result_im = bf_sel ? sum_im : tw_out_im;

    // ================================================================
    // 8.  Sign-extend output to MAX_WL
    // ================================================================
    generate
        if (MAX_WL > REG_WL) begin : gen_sext
            assign dout_re = {{(MAX_WL - REG_WL){result_re[REG_WL-1]}}, result_re};
            assign dout_im = {{(MAX_WL - REG_WL){result_im[REG_WL-1]}}, result_im};
        end else begin : gen_pass
            assign dout_re = result_re;
            assign dout_im = result_im;
        end
    endgenerate

endmodule
