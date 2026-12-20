//=====================================================================
// fixed_round_sat.sv
//
// Generic fixed-point requantizer: IN_WL/IN_FRAC -> OUT_WL/OUT_FRAC.
// Two's-complement, format Q(INT).(FRAC), WL = INT + FRAC + 1 (sign
// bit counted separately in the parameter interface but included in
// the total word length WL here).
//
// Rounding rule  (matches MATLAB fi default RoundingMethod = 'Nearest'):
//   When OUT_FRAC < IN_FRAC (we are discarding low-order fraction
//   bits), add the MSB of the bits about to be discarded — worth
//   exactly half an output LSB — into the LSB of the kept bits, then
//   drop the remaining fractional bits with an arithmetic right shift.
//   This is the classic "add 0.5 LSB, then truncate" scheme. When
//   OUT_FRAC >= IN_FRAC the extra fraction bits are zero-filled
//   (no rounding required).
//
// Overflow rule  (matches MATLAB fi default OverflowAction = 'Saturate'):
//   After rounding + alignment the result is clamped to the signed
//   representable range [-(2^(OUT_WL-1)), +(2^(OUT_WL-1))-1].
//
// Usage: instantiated four times inside generic_butterfly — once for
//   each of sum_re, sum_im, diff_re, diff_im.
//=====================================================================
module fixed_round_sat #(
    parameter int IN_WL    = 33,   // total input width  (sign + int + frac)
    parameter int IN_FRAC  = 28,   // input fraction length
    parameter int OUT_WL   = 32,   // total output width (sign + int + frac)
    parameter int OUT_FRAC = 28    // output fraction length
) (
    input  logic signed [IN_WL-1:0]  in,
    output logic signed [OUT_WL-1:0] out
);

    // SHIFT > 0 : dropping fraction bits  -> round then right-shift
    // SHIFT < 0 : gaining fraction bits   -> exact left-shift (zero-fill)
    // SHIFT = 0 : same fractional scaling -> pass-through (may still need saturation)
    localparam int SHIFT = IN_FRAC - OUT_FRAC;

    // ALIGN_WL is wide enough to hold the rounded/shifted value before
    // saturation, with headroom so that adding the round bit cannot
    // silently overflow an intermediate wire.
    localparam int ALIGN_WL = (SHIFT < 0) ? (IN_WL - SHIFT) : (IN_WL + 2);

    logic signed [ALIGN_WL-1:0] aligned;

    generate
        // ---------------------------------------------------------
        // Case 1: OUT_FRAC < IN_FRAC  (SHIFT > 0)
        //   Round: add the MSB of the bits being discarded (bit
        //   position SHIFT-1 from the bottom of 'in'), then
        //   arithmetic-right-shift by SHIFT.
        // ---------------------------------------------------------
        if (SHIFT > 0) begin : g_round
            localparam logic signed [ALIGN_WL-1:0] ROUND_BIT = (1 <<< (SHIFT - 1));

            wire signed [ALIGN_WL-1:0] in_ext  = {{2{in[IN_WL-1]}}, in};
            wire signed [ALIGN_WL-1:0] rounded = in_ext + ROUND_BIT;

            assign aligned = rounded >>> SHIFT;

        // ---------------------------------------------------------
        // Case 2: OUT_FRAC > IN_FRAC  (SHIFT < 0)
        //   No rounding — just sign-extend and left-shift (the new
        //   least-significant fraction bits are zero).
        // ---------------------------------------------------------
        end else if (SHIFT < 0) begin : g_grow
            wire signed [ALIGN_WL-1:0] in_ext = {{(-SHIFT){in[IN_WL-1]}}, in};

            assign aligned = in_ext <<< (-SHIFT);

        // ---------------------------------------------------------
        // Case 3: OUT_FRAC == IN_FRAC  (SHIFT == 0)
        //   No rounding or shifting — just sign-extend.
        // ---------------------------------------------------------
        end else begin : g_same
            assign aligned = {{2{in[IN_WL-1]}}, in};
        end
    endgenerate

    // ---------------------------------------------------------
    // Saturation — clamp to the signed output range
    // ---------------------------------------------------------
    localparam logic signed [ALIGN_WL-1:0] MAX_OUT =  (1 <<< (OUT_WL - 1)) - 1;
    localparam logic signed [ALIGN_WL-1:0] MIN_OUT = -(1 <<< (OUT_WL - 1));

    always_comb begin
        if      (aligned > MAX_OUT) out = MAX_OUT[OUT_WL-1:0];
        else if (aligned < MIN_OUT) out = MIN_OUT[OUT_WL-1:0];
        else                        out = aligned[OUT_WL-1:0];
    end

endmodule
