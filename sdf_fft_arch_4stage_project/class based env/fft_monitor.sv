//=====================================================================
// fft_monitor.sv
//
// Monitor: watches the DUT output interface and captures a complete
// FFT frame every time dout_valid pulses HIGH.
//
// Each captured frame is packaged as an fft_result and sent to the
// scoreboard via a mailbox.
class fft_monitor;

    virtual fft_if vif;
    mailbox #(fft_result) mon_mbx;          // monitor → scoreboard
    int frame_cnt;

    function new(virtual fft_if vif,
                 mailbox #(fft_result) mon_mbx);
        this.vif       = vif;
        this.mon_mbx   = mon_mbx;
        this.frame_cnt = 0;
    endfunction

    // ----------------------------------------------------------------
    // run()  — wait for dout_valid, capture all N outputs
    // ----------------------------------------------------------------
    task run();
        fft_result res;

        // Wait for reset de-assertion
        @(posedge vif.rst_n);

        forever begin
            @(posedge vif.clk);

            // Check for valid pulse
            if (vif.mon_cb.dout_valid === 1'b1) begin
                res = new();
                res.seed_id = frame_cnt + 1;  // 1-based to match file

                // Capture all N output bins
                for (int k = 0; k < N; k++) begin
                    res.dout_re[k] = vif.mon_cb.dout_re[k];
                    res.dout_im[k] = vif.mon_cb.dout_im[k];
                end

                frame_cnt++;
                $display("[MONITOR] Captured frame %0d at time %0t", frame_cnt, $time);

                // Send to scoreboard
                mon_mbx.put(res);
            end
        end
    endtask

endclass
