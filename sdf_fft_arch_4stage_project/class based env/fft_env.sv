//=====================================================================
// fft_env.sv
//
// Top-level environment class that assembles all verification
// components: stimulus, driver, monitor, and scoreboard.
// Connected through mailboxes and a shared virtual interface.
class fft_env;

    // ---- Components ----
    fft_stimulus   stim;
    fft_driver     drv;
    fft_monitor    mon;
    fft_scoreboard scb;

    // ---- Mailboxes ----
    mailbox #(fft_transaction) drv_mbx;     // stimulus → driver
    mailbox #(fft_transaction) scb_exp_mbx; // driver → scoreboard (expected)
    mailbox #(fft_result)      scb_act_mbx; // monitor → scoreboard (actual)

    // ---- Interface handle ----
    virtual fft_if vif;

    // ----------------------------------------------------------------
    // Constructor
    // ----------------------------------------------------------------
    function new(virtual fft_if vif);
        this.vif = vif;

        // Create mailboxes
        drv_mbx     = new();
        scb_exp_mbx = new();
        scb_act_mbx = new();

        // Create components
        stim = new();
        drv  = new(vif, drv_mbx, scb_exp_mbx);
        mon  = new(vif, scb_act_mbx);
        scb  = new(scb_exp_mbx, scb_act_mbx);
    endfunction

    // ----------------------------------------------------------------
    // run()  — load stimulus, seed mailboxes, launch all tasks
    // ----------------------------------------------------------------
    task run(string stim_file, int num_frames = 0);
        int frames_to_run;

        // Load test vectors from MATLAB file
        stim.load(stim_file);

        if (num_frames <= 0 || num_frames > stim.num_frames)
            frames_to_run = stim.num_frames;
        else
            frames_to_run = num_frames;

        $display("[ENV] Running %0d frames", frames_to_run);

        // Feed all transactions into the driver mailbox
        for (int i = 0; i < frames_to_run; i++)
            drv_mbx.put(stim.frames[i]);

        // Launch driver, monitor, scoreboard in parallel
        fork
            drv.run();
            mon.run();
            scb.run();
        join_none

        // Wait until all expected frames have been compared
        wait (scb.frame_cnt == frames_to_run);

        // Allow a few extra clocks for settling
        repeat (10) @(posedge vif.clk);

        // Print summary report
        scb.report();
    endtask

endclass
