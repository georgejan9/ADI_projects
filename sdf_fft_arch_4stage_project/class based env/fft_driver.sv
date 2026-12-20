//=====================================================================
// fft_driver.sv
//
// Driver: takes fft_transaction objects from the stimulus queue and
// drives them onto the DUT's serial input port, one sample per clock.
//
// Protocol:
//   1. Assert en = 1.
//   2. Drive N input samples (din_re, din_im) on consecutive clocks.
//   3. Between frames, the driver continues with en = 1 and drives
//      zeros for N clocks to flush the pipeline (matches the MATLAB
//      model's zero-padding: TOTAL = N + LATENCY, the extra N-1
//      zeros are already accounted for by continuous pipelining).
class fft_driver;

    virtual fft_if vif;
    mailbox #(fft_transaction) drv_mbx;     // stimulus → driver
    mailbox #(fft_transaction) scb_mbx;     // driver → scoreboard (copy)

    function new(virtual fft_if vif,
                 mailbox #(fft_transaction) drv_mbx,
                 mailbox #(fft_transaction) scb_mbx);
        this.vif     = vif;
        this.drv_mbx = drv_mbx;
        this.scb_mbx = scb_mbx;
    endfunction

    // ----------------------------------------------------------------
    // run()  — main loop: pull transactions and drive them serially
    // ----------------------------------------------------------------
    task run();
        fft_transaction tr;

        // Wait for reset de-assertion
        @(posedge vif.rst_n);
        @(posedge vif.clk);

        forever begin
            // Try to get the next transaction
            if (drv_mbx.num() > 0) begin
                drv_mbx.get(tr);
                $display("[DRIVER ] Driving frame seed=%0d", tr.seed_id);

                // Send a copy to the scoreboard
                scb_mbx.put(tr.copy());

                // Drive N input samples
                for (int k = 0; k < N; k++) begin
                    @(posedge vif.clk);
                    vif.drv_cb.en     <= 1'b1;
                    vif.drv_cb.din_re <= real_to_x(tr.x_re[k]);
                    vif.drv_cb.din_im <= real_to_x(tr.x_im[k]);
                end
            end else begin
                // No more frames — drive zeros with en=1 to keep the pipeline flushing
                @(posedge vif.clk);
                vif.drv_cb.en     <= 1'b1;
                vif.drv_cb.din_re <= '0;
                vif.drv_cb.din_im <= '0;
            end
        end
    endtask

endclass
