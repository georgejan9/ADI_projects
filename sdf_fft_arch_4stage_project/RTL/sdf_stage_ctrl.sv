//=====================================================================
// sdf_stage_ctrl.sv
//
// Generic control block for a single stage of a radix-2 SDF FFT.
// Parameterized by FFT size (N) and 1-based stage number, so the
// same module instantiates every stage — each with its own delay
// depth and twiddle stride derived automatically.
//
// Matches the MATLAB model's per-stage control flow:
//
//   d     = N / 2^STAGE_NUM          (delay depth)
//   phase = mod(t, 2*d)
//
//   if phase < d        → LOAD phase
//       • shift register: push stageIn, pop delayed sample
//       • twiddle:        multiply popped sample by W^(k * stride)
//       • stage output:   twiddle-multiplied sample
//
//   else                → BUTTERFLY phase
//       • butterfly:      sum = old + stageIn,  diff = old - stageIn
//       • shift register: push diff (feedback)
//       • stage output:   sum
//
// Outputs:
//   bf_sel   — 0 during LOAD phase, 1 during BUTTERFLY phase.
//              Controls:
//                • shift-register write mux:  0 → stageIn, 1 → diff
//                • stage output mux:          0 → twiddle out, 1 → sum
//
//   tw_addr  — twiddle ROM address = k * 2^(STAGE_NUM-1), where k
//              cycles 0 … DELAY-1 during each LOAD phase. This
//              indexes a shared N/2-deep ROM where entry i = W^i.
//              Valid only when bf_sel == 0.
//
// The phase counter width equals $clog2(PERIOD) = $clog2(2*DELAY),
// so the counter wraps at exactly PERIOD with no explicit comparison.
// bf_sel is simply the MSB of the counter  (< DELAY ↔ MSB == 0).
//=====================================================================
module sdf_stage_ctrl #(
    parameter int N         = 16,   // FFT size (power of 2, >= 4)
    parameter int STAGE_NUM = 1     // 1-based stage index (1 … log2(N))
) (
    input  logic                    clk,
    input  logic                    rst_n,
    input  logic                    en,         // pipeline enable (1 sample / cycle)

    output logic                    bf_sel,     // 0 = LOAD,  1 = BUTTERFLY
    output logic [$clog2(N/2)-1:0]  tw_addr     // twiddle ROM address (valid when bf_sel==0)
);

    // ----------------------------------------------------------------
    // Derived constants
    // ----------------------------------------------------------------
    localparam int DELAY   = N / (1 << STAGE_NUM);    // delay depth for this stage
    localparam int PERIOD  = 2 * DELAY;                // full LOAD+BF cycle length
    localparam int CNT_W   = $clog2(PERIOD);           // counter width (PERIOD is power-of-2)
    localparam int ADDR_W  = $clog2(N / 2);            // shared twiddle ROM address width

    // ----------------------------------------------------------------
    // Phase counter — counts 0 … PERIOD-1, wraps naturally
    //   Bit width = log2(PERIOD), so overflow == wrap at PERIOD.
    // ----------------------------------------------------------------
    logic [CNT_W-1:0] phase_cnt;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            phase_cnt <= '0;
        else if (en)
            phase_cnt <= phase_cnt + 1'b1;
    end

    // ----------------------------------------------------------------
    // bf_sel — MSB of phase_cnt
    //   phase_cnt < DELAY  ↔  MSB == 0  →  LOAD phase
    //   phase_cnt >= DELAY ↔  MSB == 1  →  BUTTERFLY phase
    // ----------------------------------------------------------------
    assign bf_sel = phase_cnt[CNT_W-1];

    // ----------------------------------------------------------------
    // Twiddle ROM address
    //   During LOAD phase, k = phase_cnt[CNT_W-2 : 0]  (0 … DELAY-1).
    //   ROM address = k << (STAGE_NUM-1), i.e. k * stride.
    //
    //   Stage 1, N=16 : k = 0–7, stride 1  → addr 0,1,2,3,4,5,6,7
    //   Stage 2, N=16 : k = 0–3, stride 2  → addr 0,2,4,6
    //   Stage 3, N=16 : k = 0–1, stride 4  → addr 0,4
    //   Stage 4, N=16 : k = 0,   stride 8  → addr 0  (no twiddle)
    //
    //   For the last stage (DELAY==1), k is always 0 and tw_addr is
    //   fixed at 0 (W^0 = 1), so the twiddle multiply is a no-op;
    //   the parent can omit the multiplier entirely.
    // ----------------------------------------------------------------
    generate
        if (DELAY > 1) begin : gen_tw_addr
            // k occupies the lower CNT_W-1 bits of the phase counter
            logic [ADDR_W-1:0] k;
            assign k = ADDR_W'(phase_cnt[CNT_W-2:0]);
            assign tw_addr = k << (STAGE_NUM - 1);
        end else begin : gen_tw_last
            // DELAY == 1 (last stage): address is constant 0
            assign tw_addr = '0;
        end
    endgenerate

endmodule
