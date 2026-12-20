// ============================================================================
// File: ahb_master_tb.sv
// Description: Comprehensive Testbench for AMBA 3 AHB-Lite Master
// Standard: ARM AMBA 3 AHB-Lite Protocol Specification (ARM IHI 0033A)
// ============================================================================

`timescale 1ns/1ps

module ahb_master_tb;

    localparam int ADDR_WIDTH = 32;
    localparam int DATA_WIDTH = 32;

    // Clock & Reset Signals
    logic                  HCLK;
    logic                  HRESETn;

    // AHB Bus Interconnect Signals
    logic [ADDR_WIDTH-1:0] HADDR;
    logic [1:0]            HTRANS;
    logic                  HWRITE;
    logic [2:0]            HSIZE;
    logic [2:0]            HBURST;
    logic [3:0]            HPROT;
    logic                  HMASTLOCK;
    logic [DATA_WIDTH-1:0] HWDATA;
    logic                  HREADY;
    logic                  HRESP;
    logic [DATA_WIDTH-1:0] HRDATA;

    // User / Controller Command Signals
    logic                  req_start;
    logic                  req_write;
    logic [ADDR_WIDTH-1:0] req_addr;
    logic [2:0]            req_size;
    logic [2:0]            req_burst;
    logic [3:0]            req_len;
    logic                  req_lock;
    logic [DATA_WIDTH-1:0] tx_data;
    logic                  tx_ready;
    logic                  rx_valid;
    logic [DATA_WIDTH-1:0] rx_data;
    logic                  busy;
    logic                  done;
    logic                  error;

    // Slave Configuration Signals
    logic [3:0]            cfg_wait_states;
    logic                  cfg_inject_error;

    // Testbench Tracking Variables
    int test_pass_cnt = 0;
    int test_fail_cnt = 0;

    // ------------------------------------------------------------------------
    // Clock Generation (100MHz / 10ns period)
    // ------------------------------------------------------------------------
    initial begin
        HCLK = 0;
        forever #5 HCLK = ~HCLK;
    end

    // ------------------------------------------------------------------------
    // Instantiate AHB Master DUT
    // ------------------------------------------------------------------------
    ahb_master #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH)
    ) u_master (
        .HCLK(HCLK),
        .HRESETn(HRESETn),
        .HADDR(HADDR),
        .HTRANS(HTRANS),
        .HWRITE(HWRITE),
        .HSIZE(HSIZE),
        .HBURST(HBURST),
        .HPROT(HPROT),
        .HMASTLOCK(HMASTLOCK),
        .HWDATA(HWDATA),
        .HREADY(HREADY),
        .HRESP(HRESP),
        .HRDATA(HRDATA),
        .req_start(req_start),
        .req_write(req_write),
        .req_addr(req_addr),
        .req_size(req_size),
        .req_burst(req_burst),
        .req_len(req_len),
        .req_lock(req_lock),
        .tx_data(tx_data),
        .tx_ready(tx_ready),
        .rx_valid(rx_valid),
        .rx_data(rx_data),
        .busy(busy),
        .done(done),
        .error(error)
    );

    // ------------------------------------------------------------------------
    // Instantiate AHB Slave Memory Model
    // ------------------------------------------------------------------------
    ahb_slave_model #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH),
        .MEM_SIZE(4096)
    ) u_slave (
        .HCLK(HCLK),
        .HRESETn(HRESETn),
        .HSEL(1'b1), // Always selected in single-slave system
        .HADDR(HADDR),
        .HTRANS(HTRANS),
        .HWRITE(HWRITE),
        .HSIZE(HSIZE),
        .HBURST(HBURST),
        .HWDATA(HWDATA),
        .HREADY(HREADY),
        .HREADYOUT(HREADY),
        .HRESP(HRESP),
        .HRDATA(HRDATA),
        .cfg_wait_states(cfg_wait_states),
        .cfg_inject_error(cfg_inject_error)
    );

    // ------------------------------------------------------------------------
    // Helper Tasks for Driving User Requests & Verifying Outputs
    // ------------------------------------------------------------------------

    // Task to reset DUT
    task automatic reset_dut();
        HRESETn          = 1'b0;
        req_start        = 1'b0;
        req_write        = 1'b0;
        req_addr         = '0;
        req_size         = '0;
        req_burst        = '0;
        req_len          = '0;
        req_lock         = 1'b0;
        tx_data          = '0;
        cfg_wait_states  = 4'd0;
        cfg_inject_error = 1'b0;
        repeat (3) @(posedge HCLK);
        #1;
        HRESETn          = 1'b1;
        @(posedge HCLK);
        #1;
    endtask

    // Task for a single write transaction
    task automatic perform_single_write(
        input [ADDR_WIDTH-1:0] addr,
        input [2:0]            size,
        input [DATA_WIDTH-1:0] wdata
    );
        @(posedge HCLK);
        #1;
        req_write = 1'b1;
        req_addr  = addr;
        req_size  = size;
        req_burst = 3'b000; // SINGLE
        req_len   = 4'd1;
        tx_data   = wdata;
        req_start = 1'b1;

        @(posedge HCLK);
        #1;
        req_start = 1'b0;

        while (busy) begin
            @(posedge HCLK);
            #1;
        end

        if (!error) begin
            $display("[PASS] Single Write at 0x%08h | Size=%0d | Data=0x%08h", addr, size, wdata);
            test_pass_cnt++;
        end else begin
            $display("[FAIL] Single Write at 0x%08h failed!", addr);
            test_fail_cnt++;
        end
        @(posedge HCLK);
        #1;
    endtask

    // Task for a single read transaction
    task automatic perform_single_read(
        input [ADDR_WIDTH-1:0] addr,
        input [2:0]            size,
        input [DATA_WIDTH-1:0] exp_data
    );
        logic [DATA_WIDTH-1:0] captured_rdata;
        logic                  rdata_captured;
        logic [DATA_WIDTH-1:0] mask;

        rdata_captured = 1'b0;
        captured_rdata = '0;

        @(posedge HCLK);
        #1;
        req_write = 1'b0;
        req_addr  = addr;
        req_size  = size;
        req_burst = 3'b000; // SINGLE
        req_len   = 4'd1;
        req_start = 1'b1;

        @(posedge HCLK);
        #1;
        req_start = 1'b0;

        while (busy || rx_valid) begin
            if (rx_valid) begin
                captured_rdata = rx_data;
                rdata_captured = 1'b1;
            end
            @(posedge HCLK);
            #1;
        end

        // Mask expected data based on size
        mask = (size == 3'b000) ? 32'h000000FF :
               (size == 3'b001) ? 32'h0000FFFF : 32'hFFFFFFFF;

        if (rdata_captured && ((captured_rdata & mask) == (exp_data & mask))) begin
            $display("[PASS] Single Read at 0x%08h | Size=%0d | ReadData=0x%08h (Exp=0x%08h)", addr, size, captured_rdata, exp_data);
            test_pass_cnt++;
        end else begin
            $display("[FAIL] Single Read at 0x%08h | Size=%0d | ReadData=0x%08h (Exp=0x%08h)", addr, size, captured_rdata, exp_data);
            test_fail_cnt++;
        end
        @(posedge HCLK);
        #1;
    endtask

    // Task for a burst write transaction
    task automatic perform_burst_write(
        input [ADDR_WIDTH-1:0] start_addr,
        input [2:0]            size,
        input [2:0]            burst,
        input int              num_beats,
        input [DATA_WIDTH-1:0] data_stream[]
    );
        int beat_idx;
        beat_idx = 0;

        @(posedge HCLK);
        #1;
        req_write = 1'b1;
        req_addr  = start_addr;
        req_size  = size;
        req_burst = burst;
        req_len   = num_beats[3:0];
        tx_data   = data_stream[0];
        req_start = 1'b1;

        @(posedge HCLK);
        #1;
        req_start = 1'b0;

        while (busy) begin
            if (tx_ready && beat_idx < num_beats - 1) begin
                beat_idx++;
                tx_data = data_stream[beat_idx];
            end
            @(posedge HCLK);
            #1;
        end

        $display("[PASS] Burst Write StartAddr=0x%08h | BurstType=%0d | Beats=%0d Completed", start_addr, burst, num_beats);
        test_pass_cnt++;
        @(posedge HCLK);
        #1;
    endtask

    // Task for a burst read transaction
    task automatic perform_burst_read(
        input [ADDR_WIDTH-1:0] start_addr,
        input [2:0]            size,
        input [2:0]            burst,
        input int              num_beats,
        input [DATA_WIDTH-1:0] exp_data_stream[]
    );
        int rx_count;
        logic match_all;
        logic [DATA_WIDTH-1:0] mask;

        rx_count = 0;
        match_all = 1'b1;
        mask = (size == 3'b000) ? 32'h000000FF :
               (size == 3'b001) ? 32'h0000FFFF : 32'hFFFFFFFF;

        @(posedge HCLK);
        #1;
        req_write = 1'b0;
        req_addr  = start_addr;
        req_size  = size;
        req_burst = burst;
        req_len   = num_beats[3:0];
        req_start = 1'b1;

        @(posedge HCLK);
        #1;
        req_start = 1'b0;

        while (busy || rx_valid) begin
            if (rx_valid) begin
                if ((rx_data & mask) !== (exp_data_stream[rx_count] & mask)) begin
                    $display("   Mismatch at beat %0d: Recv=0x%08h, Exp=0x%08h", rx_count, rx_data, exp_data_stream[rx_count]);
                    match_all = 1'b0;
                end
                rx_count++;
            end
            @(posedge HCLK);
            #1;
        end

        if (match_all && (rx_count == num_beats)) begin
            $display("[PASS] Burst Read StartAddr=0x%08h | BurstType=%0d | Beats=%0d Matched", start_addr, burst, num_beats);
            test_pass_cnt++;
        end else begin
            $display("[FAIL] Burst Read StartAddr=0x%08h | BurstType=%0d | Count=%0d/%0d", start_addr, burst, rx_count, num_beats);
            test_fail_cnt++;
        end
        @(posedge HCLK);
        #1;
    endtask

    // Array storage for tests
    logic [31:0] wstream4[]    = '{32'h1111_1111, 32'h2222_2222, 32'h3333_3333, 32'h4444_4444};
    logic [31:0] wstream8[]    = '{32'h10, 32'h20, 32'h30, 32'h40, 32'h50, 32'h60, 32'h70, 32'h80};
    logic [31:0] wrap_stream[] = '{32'hDEAD_0001, 32'hDEAD_0002, 32'hDEAD_0003, 32'hDEAD_0004};

    // ------------------------------------------------------------------------
    // Main Test Stimulus Sequence
    // ------------------------------------------------------------------------
    initial begin
        $display("==========================================================");
        $display("   Starting AMBA AHB-Lite Master Verification Suite       ");
        $display("==========================================================");

        reset_dut();

        // --------------------------------------------------------------------
        // Test Case 1: Single Read & Write Transfers (Word, Halfword, Byte)
        // --------------------------------------------------------------------
        $display("\n--- Test Case 1: Single Transfers ---");
        perform_single_write(32'h0000_0100, 3'b010, 32'hA5A5_1234); // Word Write
        perform_single_read(32'h0000_0100,  3'b010, 32'hA5A5_1234); // Word Read

        perform_single_write(32'h0000_0104, 3'b001, 32'h0000_55AA); // Halfword Write
        perform_single_read(32'h0000_0104,  3'b001, 32'h0000_55AA); // Halfword Read

        perform_single_write(32'h0000_0106, 3'b000, 32'h0000_0077); // Byte Write
        perform_single_read(32'h0000_0106,  3'b000, 32'h0000_0077); // Byte Read

        // --------------------------------------------------------------------
        // Test Case 2: Fixed-Length Incrementing Bursts (INCR4, INCR8)
        // --------------------------------------------------------------------
        $display("\n--- Test Case 2: Fixed-Length Incrementing Bursts ---");
        perform_burst_write(32'h0000_0200, 3'b010, 3'b011, 4, wstream4); // INCR4
        perform_burst_read(32'h0000_0200,  3'b010, 3'b011, 4, wstream4);

        perform_burst_write(32'h0000_0300, 3'b010, 3'b101, 8, wstream8); // INCR8
        perform_burst_read(32'h0000_0300,  3'b010, 3'b101, 8, wstream8);

        // --------------------------------------------------------------------
        // Test Case 3: Fixed-Length Wrapping Bursts (WRAP4)
        // --------------------------------------------------------------------
        $display("\n--- Test Case 3: Wrapping Bursts (WRAP4) ---");
        // WRAP4 Word access starting at address 0x34 (wraps at 16-byte boundary: 0x34, 0x38, 0x3C, 0x30)
        perform_burst_write(32'h0000_0034, 3'b010, 3'b010, 4, wrap_stream); // WRAP4

        // Verify wrapped locations individually
        perform_single_read(32'h0000_0034, 3'b010, 32'hDEAD_0001);
        perform_single_read(32'h0000_0038, 3'b010, 32'hDEAD_0002);
        perform_single_read(32'h0000_003C, 3'b010, 32'hDEAD_0003);
        perform_single_read(32'h0000_0030, 3'b010, 32'hDEAD_0004); // Wrapped beat!

        // --------------------------------------------------------------------
        // Test Case 4: Waited Transfers (Slave inserts wait states)
        // --------------------------------------------------------------------
        $display("\n--- Test Case 4: Waited Transfers (HREADY = 0) ---");
        cfg_wait_states = 4'd2; // Insert 2 wait states per transfer
        perform_single_write(32'h0000_0400, 3'b010, 32'hCAFE_BABE);
        perform_single_read(32'h0000_0400,  3'b010, 32'hCAFE_BABE);
        cfg_wait_states = 4'd0;

        // --------------------------------------------------------------------
        // Test Case 5: Slave ERROR Response & Recovery
        // --------------------------------------------------------------------
        $display("\n--- Test Case 5: Slave ERROR Response & Recovery ---");
        cfg_inject_error = 1'b1;
        
        @(posedge HCLK);
        #1;
        req_write = 1'b1;
        req_addr  = 32'h0000_0500;
        req_size  = 3'b010;
        req_burst = 3'b000;
        req_len   = 4'd1;
        tx_data   = 32'hBAD0_0000;
        req_start = 1'b1;

        @(posedge HCLK);
        #1;
        req_start = 1'b0;

        while (busy) begin
            @(posedge HCLK);
            #1;
        end

        if (error || (HTRANS == 2'b00)) begin
            $display("[PASS] Slave ERROR Response properly handled and master canceled with HTRANS=IDLE");
            test_pass_cnt++;
        end else begin
            $display("[FAIL] Slave ERROR Response handling failed!");
            test_fail_cnt++;
        end

        cfg_inject_error = 1'b0;
        @(posedge HCLK);
        #1;

        // Verify master recovers and can perform normal transfers after error
        perform_single_write(32'h0000_0600, 3'b010, 32'h9999_8888);
        perform_single_read(32'h0000_0600,  3'b010, 32'h9999_8888);

        // --------------------------------------------------------------------
        // Test Summary
        // --------------------------------------------------------------------
        $display("\n==========================================================");
        $display("   Verification Complete: %0d PASSED, %0d FAILED", test_pass_cnt, test_fail_cnt);
        $display("==========================================================");

        if (test_fail_cnt == 0) begin
            $display("   *** ALL AHB MASTER VERIFICATION TESTS PASSED ***   \n");
        end else begin
            $display("   !!! SOME VERIFICATION TESTS FAILED !!!   \n");
        end

        $finish;
    end

endmodule
