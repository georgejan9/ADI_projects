//=====================================================================
// twiddle_rom.sv
//
// Pre-computed twiddle-factor ROM for an N-point radix-2 SDF FFT.
//
// Stores W^k = exp(-j·2π·k/N) for k = 0, 1, …, N/2-1 as signed
// fixed-point constants.  Index k selects W^k directly — every stage
// of the SDF pipeline addresses into this same ROM with its own
// stride:
//     Stage 1 : k = 0,1,2,…,N/2-1     (stride 1)
//     Stage 2 : k = 0,2,4,…,N/2-2     (stride 2)
//     Stage s : k = 0, 2^(s-1), …      (stride 2^(s-1))
//
// Fixed-point conversion of cos/sin values uses "round to nearest"
// (add half-LSB then truncate toward zero for positive, subtract
// half-LSB then truncate for negative), matching MATLAB fi's default
// RoundingMethod = 'Nearest' used in
//     w = cast_(exp(-1j*2*pi*expnt/N), T.multS)
//
// Fixed-point convention (same as generic_butterfly / generic_cmult):
//   Two's complement, Q(TW_INT).(TW_FRAC).
//   WL = 1 (sign) + TW_INT + TW_FRAC.
//
// Parameters:
//   N        — FFT size (must be a power of 2, >= 4)
//   TW_INT   — integer bits for twiddle (excludes sign)
//   TW_FRAC  — fraction bits for twiddle
//
// Output is purely combinational (no clock).
//=====================================================================
module twiddle_rom #(
    parameter int N       = 16,   // FFT size (power of 2, >= 4)
    parameter int TW_INT  = 1,    // integer bits  (excludes sign)
    parameter int TW_FRAC = 8     // fraction bits
) (
    input  logic [$clog2(N/2)-1:0]         addr,    // twiddle index k  (0 … N/2-1)
    output logic signed [TW_INT+TW_FRAC:0] tw_re,   // Re{W^k} =  cos(2πk/N)
    output logic signed [TW_INT+TW_FRAC:0] tw_im    // Im{W^k} = -sin(2πk/N)
);

    // ----------------------------------------------------------------
    // Derived constants
    // ----------------------------------------------------------------
    localparam int  WL    = TW_INT + TW_FRAC + 1;   // total word length
    localparam int  DEPTH = N / 2;                   // number of unique twiddles
    localparam real PI    = 3.14159265358979323846;

    // ----------------------------------------------------------------
    // Real-to-fixed conversion  (elaboration-time only)
    //   Round to nearest: scale by 2^FRAC, add ±0.5, truncate.
    //   Matches MATLAB fi 'Nearest' rounding for the twiddle cast.
    // ----------------------------------------------------------------
    function automatic logic signed [WL-1:0] real_to_fixed(input real val);
        real scaled;
        scaled = val * (2.0 ** TW_FRAC);
        if (scaled >= 0.0)
            return WL'(signed'($rtoi(scaled + 0.5)));
        else
            return WL'(signed'($rtoi(scaled - 0.5)));
    endfunction

    // ----------------------------------------------------------------
    // Cosine twiddle: cos(-2πk/N) for a given index k
    // ----------------------------------------------------------------
    function automatic logic signed [WL-1:0] cos_tw(input int k);
        real angle;
        angle = -2.0 * PI * real'(k) / real'(N);
        return real_to_fixed($cos(angle));
    endfunction

    // ----------------------------------------------------------------
    // Sine twiddle: sin(-2πk/N) for a given index k
    // ----------------------------------------------------------------
    function automatic logic signed [WL-1:0] sin_tw(input int k);
        real angle;
        angle = -2.0 * PI * real'(k) / real'(N);
        return real_to_fixed($sin(angle));
    endfunction

    // ----------------------------------------------------------------
    // ROM arrays — filled by generate at elaboration time
    // ----------------------------------------------------------------
    wire signed [WL-1:0] rom_re [0:DEPTH-1];
    wire signed [WL-1:0] rom_im [0:DEPTH-1];

    genvar i;
    generate
        for (i = 0; i < DEPTH; i = i + 1) begin : gen_twiddle
            assign rom_re[i] = cos_tw(i);
            assign rom_im[i] = sin_tw(i);
        end
    endgenerate

    // ----------------------------------------------------------------
    // Combinational read — addr selects W^addr
    // ----------------------------------------------------------------
    assign tw_re = rom_re[addr];
    assign tw_im = rom_im[addr];

endmodule
