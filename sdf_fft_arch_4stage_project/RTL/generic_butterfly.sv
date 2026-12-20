//=====================================================================
// generic_butterfly.sv
//
// Generic complex radix-2 butterfly (add / subtract) for a fixed-point
// SDF FFT datapath.  Parameterized independently for input and output
// fixed-point format so that the same module can be instantiated for
// every stage of sdf_fft16_core.m — each stage has its own T.regN
// word-length / fraction-length pair from sdf_fft16_types.m.
//
//   SUM  = A + B
//   DIFF = A - B
//
// Precision model (matches the MATLAB reference exactly):
//   1. The add / subtract is computed at FULL precision.
//      An N-bit + N-bit signed addition always fits in N+1 bits
//      with no information loss — identical to the MATLAB model
//      where sumv = old + stageIn (computed at full fi precision)
//      before any cast().
//
//   2. The exact result is then requantized to the output format via
//      fixed_round_sat, which implements:
//        • Rounding  — add the MSB of the discarded fraction bits into
//          the output LSB, then truncate.  This matches MATLAB fi's
//          default RoundingMethod = 'Nearest'.
//        • Saturation — clamp to the signed output range.  This matches
//          MATLAB fi's default OverflowAction = 'Saturate'.
//
// Fixed-point convention:
//   Two's complement, Q(INT).(FRAC).
//   WL = 1 (sign) + INT + FRAC.
//   A and B share the input format; SUM and DIFF share the output
//   format.
//
// Note: twiddle-factor multiplication  (pre * w  in the MATLAB model)
// is a separate operation and is NOT part of this unit — this module
// covers only the add / subtract half of each SDF stage.
//=====================================================================
module generic_butterfly #(
    parameter int IN_INT   = 4,    // input integer bits  (excludes sign)
    parameter int IN_FRAC  = 8,    // input fraction bits
    parameter int OUT_INT  = 4,    // output integer bits (excludes sign)
    parameter int OUT_FRAC = 8     // output fraction bits
) (
    // --- operand A  (complex, Q(IN_INT).(IN_FRAC), signed) -----------
    input  logic signed [IN_INT+IN_FRAC:0]   a_re,
    input  logic signed [IN_INT+IN_FRAC:0]   a_im,

    // --- operand B  (complex, same format as A) ----------------------
    input  logic signed [IN_INT+IN_FRAC:0]   b_re,
    input  logic signed [IN_INT+IN_FRAC:0]   b_im,

    // --- SUM = A + B   (complex, Q(OUT_INT).(OUT_FRAC), signed) ------
    output logic signed [OUT_INT+OUT_FRAC:0] sum_re,
    output logic signed [OUT_INT+OUT_FRAC:0] sum_im,

    // --- DIFF = A - B  (complex, same format as SUM) -----------------
    output logic signed [OUT_INT+OUT_FRAC:0] diff_re,
    output logic signed [OUT_INT+OUT_FRAC:0] diff_im
);

    // ----------------------------------------------------------------
    // Derived widths
    // ----------------------------------------------------------------
    localparam int IN_WL   = IN_INT  + IN_FRAC  + 1;   // total input  word length (incl. sign)
    localparam int OUT_WL  = OUT_INT + OUT_FRAC + 1;    // total output word length (incl. sign)
    localparam int FULL_WL = IN_WL + 1;                 // exact add/sub width (no bits lost)

    // ----------------------------------------------------------------
    // Exact complex add / subtract
    //   Sign-extend each operand by one bit before adding so the
    //   result is FULL_WL bits wide and lossless.
    // ----------------------------------------------------------------
    logic signed [FULL_WL-1:0] sum_re_full,  sum_im_full;
    logic signed [FULL_WL-1:0] diff_re_full, diff_im_full;

    assign sum_re_full  = {a_re[IN_WL-1], a_re} + {b_re[IN_WL-1], b_re};
    assign sum_im_full  = {a_im[IN_WL-1], a_im} + {b_im[IN_WL-1], b_im};
    assign diff_re_full = {a_re[IN_WL-1], a_re} - {b_re[IN_WL-1], b_re};
    assign diff_im_full = {a_im[IN_WL-1], a_im} - {b_im[IN_WL-1], b_im};

    // ----------------------------------------------------------------
    // Requantize each exact result to the output format
    //   IN_FRAC is passed through because the exact result inherits
    //   the input's fractional scaling (add/sub does not change the
    //   binary-point position).
    // ----------------------------------------------------------------
    fixed_round_sat #(
        .IN_WL   (FULL_WL ),
        .IN_FRAC (IN_FRAC ),
        .OUT_WL  (OUT_WL  ),
        .OUT_FRAC(OUT_FRAC)
    ) u_sum_re (
        .in (sum_re_full),
        .out(sum_re     )
    );

    fixed_round_sat #(
        .IN_WL   (FULL_WL ),
        .IN_FRAC (IN_FRAC ),
        .OUT_WL  (OUT_WL  ),
        .OUT_FRAC(OUT_FRAC)
    ) u_sum_im (
        .in (sum_im_full),
        .out(sum_im     )
    );

    fixed_round_sat #(
        .IN_WL   (FULL_WL ),
        .IN_FRAC (IN_FRAC ),
        .OUT_WL  (OUT_WL  ),
        .OUT_FRAC(OUT_FRAC)
    ) u_diff_re (
        .in (diff_re_full),
        .out(diff_re     )
    );

    fixed_round_sat #(
        .IN_WL   (FULL_WL ),
        .IN_FRAC (IN_FRAC ),
        .OUT_WL  (OUT_WL  ),
        .OUT_FRAC(OUT_FRAC)
    ) u_diff_im (
        .in (diff_im_full),
        .out(diff_im     )
    );

endmodule
