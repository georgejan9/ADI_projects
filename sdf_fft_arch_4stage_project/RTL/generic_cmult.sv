//=====================================================================
// generic_cmult.sv
//
// Generic fixed-point complex multiplier for the SDF FFT twiddle
// stage.  Matches the MATLAB model's  cast_(pre * w, T.regN)  where
// 'pre' (data) and 'w' (twiddle factor) may have different fixed-point
// formats and the product is requantized to an independent output
// format.
//
// Complex multiply:
//   P_re = A_re * B_re  -  A_im * B_im
//   P_im = A_re * B_im  +  A_im * B_re
//
// Precision model (matches MATLAB fi behaviour):
//   1. Each real multiply  (A_WL bits × B_WL bits)  produces an exact
//      (A_WL + B_WL)-bit product with fraction = A_FRAC + B_FRAC.
//   2. The cross-term subtract / add needs one extra bit, giving a
//      full-precision result of (A_WL + B_WL + 1) bits.
//   3. That exact result is requantized to the output format via
//      fixed_round_sat:
//        • Rounding  — add MSB of discarded fraction bits into the
//          output LSB, then truncate  (MATLAB fi 'Nearest').
//        • Saturation — clamp to the signed output range
//          (MATLAB fi 'Saturate').
//
// Fixed-point convention  (same as generic_butterfly):
//   Two's complement, Q(INT).(FRAC).
//   WL = 1 (sign) + INT + FRAC.
//
// Parameters:
//   A_INT  / A_FRAC  — data   input  (operand A)
//   B_INT  / B_FRAC  — twiddle input (operand B)
//   OUT_INT / OUT_FRAC — product output
//=====================================================================
module generic_cmult #(
    parameter int A_INT    = 3,    // data integer bits    (excludes sign)
    parameter int A_FRAC   = 8,    // data fraction bits
    parameter int B_INT    = 1,    // twiddle integer bits (excludes sign)
    parameter int B_FRAC   = 8,    // twiddle fraction bits
    parameter int OUT_INT  = 3,    // output integer bits  (excludes sign)
    parameter int OUT_FRAC = 8     // output fraction bits
) (
    // --- operand A  (data, complex, signed) --------------------------
    input  logic signed [A_INT+A_FRAC:0] a_re,
    input  logic signed [A_INT+A_FRAC:0] a_im,

    // --- operand B  (twiddle, complex, signed) -----------------------
    input  logic signed [B_INT+B_FRAC:0] b_re,
    input  logic signed [B_INT+B_FRAC:0] b_im,

    // --- product P = A * B  (complex, signed) ------------------------
    output logic signed [OUT_INT+OUT_FRAC:0] p_re,
    output logic signed [OUT_INT+OUT_FRAC:0] p_im
);

    // ----------------------------------------------------------------
    // Derived widths
    // ----------------------------------------------------------------
    localparam int A_WL    = A_INT   + A_FRAC   + 1;
    localparam int B_WL    = B_INT   + B_FRAC   + 1;
    localparam int OUT_WL  = OUT_INT + OUT_FRAC + 1;

    localparam int PROD_WL   = A_WL + B_WL;        // exact real multiply width
    localparam int PROD_FRAC = A_FRAC + B_FRAC;    // fraction of the product
    localparam int FULL_WL   = PROD_WL + 1;        // +1 for the cross-term add/sub

    // ----------------------------------------------------------------
    // Four real multiplies  (exact, no bits lost)
    // ----------------------------------------------------------------
    logic signed [PROD_WL-1:0] ar_br;   // A_re * B_re
    logic signed [PROD_WL-1:0] ai_bi;   // A_im * B_im
    logic signed [PROD_WL-1:0] ar_bi;   // A_re * B_im
    logic signed [PROD_WL-1:0] ai_br;   // A_im * B_re

    assign ar_br = a_re * b_re;
    assign ai_bi = a_im * b_im;
    assign ar_bi = a_re * b_im;
    assign ai_br = a_im * b_re;

    // ----------------------------------------------------------------
    // Cross-term add / subtract  (sign-extend by 1 bit — exact)
    //   P_re = A_re*B_re  -  A_im*B_im
    //   P_im = A_re*B_im  +  A_im*B_re
    // ----------------------------------------------------------------
    logic signed [FULL_WL-1:0] p_re_full;
    logic signed [FULL_WL-1:0] p_im_full;

    assign p_re_full = {ar_br[PROD_WL-1], ar_br} - {ai_bi[PROD_WL-1], ai_bi};
    assign p_im_full = {ar_bi[PROD_WL-1], ar_bi} + {ai_br[PROD_WL-1], ai_br};

    // ----------------------------------------------------------------
    // Requantize to the output format  (round + saturate)
    // ----------------------------------------------------------------
    fixed_round_sat #(
        .IN_WL   (FULL_WL  ),
        .IN_FRAC (PROD_FRAC),
        .OUT_WL  (OUT_WL   ),
        .OUT_FRAC(OUT_FRAC )
    ) u_p_re (
        .in (p_re_full),
        .out(p_re     )
    );

    fixed_round_sat #(
        .IN_WL   (FULL_WL  ),
        .IN_FRAC (PROD_FRAC),
        .OUT_WL  (OUT_WL   ),
        .OUT_FRAC(OUT_FRAC )
    ) u_p_im (
        .in (p_im_full),
        .out(p_im     )
    );

endmodule
