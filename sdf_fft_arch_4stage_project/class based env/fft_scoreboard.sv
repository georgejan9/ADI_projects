//=====================================================================
// fft_scoreboard.sv
//
// Scoreboard: compares the DUT output (from monitor) against the
// expected MATLAB fixed-point output (from driver/stimulus).
//
// For each frame:
//   1. Receives the expected fft_transaction (from driver mailbox)
//   2. Receives the actual fft_result (from monitor mailbox)
//   3. Converts expected real values to fixed-point integers
//   4. Compares each of the N bins — reports per-bin mismatches
//   5. Tracks pass/fail counts across all frames
class fft_scoreboard;

    mailbox #(fft_transaction) exp_mbx;     // expected (from driver)
    mailbox #(fft_result)      act_mbx;     // actual   (from monitor)

    int pass_cnt;
    int fail_cnt;
    int frame_cnt;

    function new(mailbox #(fft_transaction) exp_mbx,
                 mailbox #(fft_result)      act_mbx);
        this.exp_mbx   = exp_mbx;
        this.act_mbx   = act_mbx;
        this.pass_cnt  = 0;
        this.fail_cnt  = 0;
        this.frame_cnt = 0;
    endfunction

    // ----------------------------------------------------------------
    // run()  — main comparison loop
    // ----------------------------------------------------------------
    task run();
        fft_transaction exp_tr;
        fft_result      act_res;
        int             frame_ok;

        forever begin
            // Wait for both expected and actual
            exp_mbx.get(exp_tr);
            act_mbx.get(act_res);

            frame_cnt++;
            frame_ok = 1;

            for (int k = 0; k < N; k++) begin
                // Convert MATLAB expected output (real) → fixed-point integer
                logic signed [Y_WL-1:0] exp_re_fx, exp_im_fx;
                logic signed [Y_WL-1:0] act_re_fx, act_im_fx;

                exp_re_fx = real_to_y(exp_tr.y_re[k]);
                exp_im_fx = real_to_y(exp_tr.y_im[k]);
                act_re_fx = act_res.dout_re[k];
                act_im_fx = act_res.dout_im[k];

                if (act_re_fx !== exp_re_fx || act_im_fx !== exp_im_fx) begin
                    $error("[SCB] MISMATCH seed=%0d bin=%0d  exp=(%0d, %0d)  got=(%0d, %0d)",
                           exp_tr.seed_id, k,
                           exp_re_fx, exp_im_fx,
                           act_re_fx, act_im_fx);
                    frame_ok = 0;
                end
            end

            if (frame_ok) begin
                pass_cnt++;
                $display("[SCB] PASS  seed=%0d  (%0d/%0d passed)",
                         exp_tr.seed_id, pass_cnt, frame_cnt);
            end else begin
                fail_cnt++;
                $display("[SCB] FAIL  seed=%0d  (%0d/%0d failed)",
                         exp_tr.seed_id, fail_cnt, frame_cnt);
            end
        end
    endtask

    // ----------------------------------------------------------------
    // report()  — final summary
    // ----------------------------------------------------------------
    function void report();
        $display("");
        $display("==========================================================");
        $display("  SDF FFT-16 SCOREBOARD SUMMARY");
        $display("==========================================================");
        $display("  Total frames : %0d", frame_cnt);
        $display("  Passed       : %0d", pass_cnt);
        $display("  Failed       : %0d", fail_cnt);
        $display("==========================================================");
        if (fail_cnt == 0)
            $display("  *** TEST PASSED ***");
        else
            $display("  *** TEST FAILED ***");
        $display("==========================================================");
        $display("");
    endfunction

    // ----------------------------------------------------------------
    // real_to_y()  — convert expected real to Y-format fixed-point
    //   The MATLAB file stores yFixed values as real numbers already
    //   representing the fixed-point output (e.g. -3.4921875).
    //   To get the integer representation: val * 2^Y_FRAC, round.
    // ----------------------------------------------------------------
    function automatic logic signed [Y_WL-1:0] real_to_y(input real val);
        real    scaled;
        integer ival;
        integer max_pos =  (1 <<< (Y_WL - 1)) - 1;
        integer min_neg = -(1 <<< (Y_WL - 1));
        scaled = val * (2.0 ** Y_FRAC);
        if (scaled >= 0.0)
            ival = $rtoi(scaled + 0.5);
        else
            ival = $rtoi(scaled - 0.5);
        if (ival > max_pos) ival = max_pos;
        if (ival < min_neg) ival = min_neg;
        return Y_WL'(signed'(ival));
    endfunction

endclass
