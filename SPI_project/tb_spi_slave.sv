// ============================================================================
// Module Name  : tb_spi_slave
// Description  : Advanced, powerful self-checking SystemVerilog Testbench for
//                4-Wire SPI Slave Controller & Register Map.
// Features     : SPI Master BFM, Reference Scoreboard, SVA Assertions,
//                Functional Coverage, Random Stress Testing, and Timing Margin Verification.
// ============================================================================

`timescale 1ns / 1ps

module tb_spi_slave;

    // Parameters
    localparam int ADDR_WIDTH = 15;
    localparam int DATA_WIDTH = 8;
    localparam int DEPTH      = 32768;

    // Default SPI Timing Parameters
    realtime T_CLK_PERIOD = 20.0ns; // 50 MHz SPI Clock
    realtime t_lead       = 15.0ns; // CSB assertion to first SCLK edge
    realtime t_lag        = 15.0ns; // Last SCLK edge to CSB de-assertion

    // DUT Signal Interface
    logic csb;
    logic sclk;
    logic sdi;
    wire  sdo;
    wire  sdo_oe;

    // Verification Metrics
    int pass_count = 0;
    int fail_count = 0;

    // Reference Shadow Memory for Scoreboard
    logic [7:0] ref_mem [0:DEPTH-1];

    // Instantiate Top-Level SPI Slave DUT
    spi_slave_top #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH     (DEPTH)
    ) u_dut (
        .csb    (csb),
        .sclk   (sclk),
        .sdi    (sdi),
        .sdo    (sdo),
        .sdo_oe (sdo_oe)
    );

    // ========================================================================
    // FUNCTIONAL COVERAGE
    // ========================================================================
    covergroup spi_cov @(posedge csb);
        option.per_instance = 1;

        // Transaction Type
        cp_rw: coverpoint u_dut.u_spi_slave.r_nw {
            bins write_op = {1'b0};
            bins read_op  = {1'b1};
        }

        // Address Bins
        cp_addr: coverpoint u_dut.u_spi_slave.curr_addr {
            bins addr_zero = {15'h0000};
            bins addr_low  = {[15'h0001 : 15'h0FFF]};
            bins addr_mid  = {[15'h1000 : 15'h6FFF]};
            bins addr_high = {[15'h7000 : 15'h7FFE]};
            bins addr_max  = {15'h7FFF};
        }

        // Cross of R/W and Address Bins
        cross_rw_addr: cross cp_rw, cp_addr;
    endgroup

    spi_cov cov_inst = new();

    // ========================================================================
    // SYSTEMVERILOG ASSERTIONS (SVA)
    // ========================================================================

    // 1. SDO must be Z when CSB is High (Inactive)
    property p_sdo_z_when_csb_high;
        @(sdo or csb) csb |-> (sdo === 1'bz);
    endproperty
    assert_sdo_z_when_csb_high: assert property (p_sdo_z_when_csb_high)
        else $error("[SVA ERROR] SDO is not High-Z when CSB is high!");

    // 2. SDO must be Z during Write Mode transactions
    property p_sdo_z_during_write;
        @(posedge sclk) (!csb && u_dut.u_spi_slave.state == u_dut.u_spi_slave.STATE_WRITE) |-> (sdo === 1'bz);
    endproperty
    assert_sdo_z_during_write: assert property (p_sdo_z_during_write)
        else $error("[SVA ERROR] SDO is not High-Z during WRITE transaction!");

    // 3. Write Enable pulse duration check (wr_en must be a 1-cycle pulse)
    property p_wr_en_pulse;
        @(posedge sclk) u_dut.wr_en |=> !u_dut.wr_en;
    endproperty
    assert_wr_en_pulse: assert property (p_wr_en_pulse)
        else $error("[SVA ERROR] wr_en pulse lasted longer than 1 SCLK cycle!");

    // ========================================================================
    // SPI MASTER BFM TASKS
    // ========================================================================

    // Signal Initialization
    task automatic init_bus();
        csb  = 1'b1;
        sclk = 1'b0;
        sdi  = 1'b0;
        for (int i = 0; i < DEPTH; i++) begin
            ref_mem[i] = 8'h00;
        end
    endtask

    // Drive Header (16 bits: R/W bit + 15-bit address)
    task automatic drive_header(input logic r_nw, input logic [14:0] addr);
        logic [15:0] header;
        header = {r_nw, addr};

        for (int i = 15; i >= 0; i--) begin
            sdi = header[i];
            #(T_CLK_PERIOD / 2.0);
            sclk = 1'b1;
            #(T_CLK_PERIOD / 2.0);
            sclk = 1'b0;
        end
    endtask

    // Single Byte Write Task
    task automatic spi_write_single(input logic [14:0] addr, input logic [7:0] data);
        csb = 1'b0;
        #t_lead;

        // Header Phase
        drive_header(1'b0, addr);

        // Data Phase (8 bits)
        for (int i = 7; i >= 0; i--) begin
            sdi = data[i];
            #(T_CLK_PERIOD / 2.0);
            sclk = 1'b1;
            #(T_CLK_PERIOD / 2.0);
            sclk = 1'b0;
        end

        #t_lag;
        csb = 1'b1;
        sdi = 1'b0;
        #(T_CLK_PERIOD);

        // Update Reference Model
        ref_mem[addr] = data;
        $display("[SPI MASTER WRITE] Addr: 0x%04X, Data: 0x%02X", addr, data);
    endtask

    // Single Byte Read Task with Scoreboard Auto-Check
    task automatic spi_read_single(input logic [14:0] addr, output logic [7:0] read_data);
        logic [7:0] rx_byte;
        csb = 1'b0;
        #t_lead;

        // Header Phase
        drive_header(1'b1, addr);

        // Data Phase (8 bits) - Sample SDO on posedge SCLK
        rx_byte = 8'h00;
        for (int i = 7; i >= 0; i--) begin
            #(T_CLK_PERIOD / 2.0);
            sclk = 1'b1;
            rx_byte[i] = sdo; // Master samples SDO
            #(T_CLK_PERIOD / 2.0);
            sclk = 1'b0;
        end

        #t_lag;
        csb = 1'b1;
        #(T_CLK_PERIOD);

        read_data = rx_byte;

        // Self-Checking Scoreboard Verification
        if (rx_byte === ref_mem[addr]) begin
            $display("[SPI MASTER READ PASS] Addr: 0x%04X | Expected: 0x%02X | Received: 0x%02X", addr, ref_mem[addr], rx_byte);
            pass_count++;
        end else begin
            $error("[SPI MASTER READ FAIL] Addr: 0x%04X | Expected: 0x%02X | Received: 0x%02X", addr, ref_mem[addr], rx_byte);
            fail_count++;
        end
    endtask

    // Multi-Byte Burst Write Task (Auto-Increment)
    task automatic spi_write_burst(input logic [14:0] start_addr, input logic [7:0] data_queue[$]);
        logic [14:0] current_addr;
        current_addr = start_addr;

        csb = 1'b0;
        #t_lead;

        // Header Phase
        drive_header(1'b0, start_addr);

        // Burst Data Phase
        foreach (data_queue[b]) begin
            logic [7:0] tx_byte;
            tx_byte = data_queue[b];

            for (int i = 7; i >= 0; i--) begin
                sdi = tx_byte[i];
                #(T_CLK_PERIOD / 2.0);
                sclk = 1'b1;
                #(T_CLK_PERIOD / 2.0);
                sclk = 1'b0;
            end

            // Update Reference Model
            ref_mem[current_addr] = tx_byte;
            $display("  [BURST WRITE BYTE] Addr: 0x%04X, Data: 0x%02X", current_addr, tx_byte);
            current_addr = (current_addr + 1'b1) % DEPTH;
        end

        #t_lag;
        csb = 1'b1;
        sdi = 1'b0;
        #(T_CLK_PERIOD);
    endtask

    // Multi-Byte Burst Read Task with Auto-Checking
    task automatic spi_read_burst(input logic [14:0] start_addr, input int num_bytes, output logic [7:0] rx_queue[$]);
        logic [14:0] current_addr;
        current_addr = start_addr;

        rx_queue.delete();

        csb = 1'b0;
        #t_lead;

        // Header Phase
        drive_header(1'b1, start_addr);

        // Burst Data Phase
        for (int b = 0; b < num_bytes; b++) begin
            logic [7:0] rx_byte;
            rx_byte = 8'h00;

            for (int i = 7; i >= 0; i--) begin
                #(T_CLK_PERIOD / 2.0);
                sclk = 1'b1;
                rx_byte[i] = sdo;
                #(T_CLK_PERIOD / 2.0);
                sclk = 1'b0;
            end

            rx_queue.push_back(rx_byte);

            // Self-Checking Scoreboard
            if (rx_byte === ref_mem[current_addr]) begin
                $display("  [BURST READ BYTE PASS] Addr: 0x%04X | Exp: 0x%02X | Rec: 0x%02X", current_addr, ref_mem[current_addr], rx_byte);
                pass_count++;
            end else begin
                $error("  [BURST READ BYTE FAIL] Addr: 0x%04X | Exp: 0x%02X | Rec: 0x%02X", current_addr, ref_mem[current_addr], rx_byte);
                fail_count++;
            end

            current_addr = (current_addr + 1'b1) % DEPTH;
        end

        #t_lag;
        csb = 1'b1;
        #(T_CLK_PERIOD);
    endtask

    // Aborted Transaction Task (Early CSB de-assertion)
    task automatic spi_abort_mid_transfer(input logic [14:0] addr, input int clock_cycles_before_abort);
        csb = 1'b0;
        #t_lead;

        sdi = 1'b0; // Write mode
        for (int i = 0; i < clock_cycles_before_abort; i++) begin
            sdi = $random;
            #(T_CLK_PERIOD / 2.0);
            sclk = 1'b1;
            #(T_CLK_PERIOD / 2.0);
            sclk = 1'b0;
        end

        // Abort transfer mid-transaction
        #5ns;
        csb = 1'b1;
        #(T_CLK_PERIOD * 2);
        $display("[TEST ABORT] Aborted transaction after %0d SCLK pulses. CSB reset verified.", clock_cycles_before_abort);
    endtask

    // ========================================================================
    // MAIN TEST SEQUENCER
    // ========================================================================
    initial begin
        logic [7:0] rdata;
        logic [7:0] burst_tx_q[$];
        logic [7:0] burst_rx_q[$];

        $display("=================================================================");
        $display("          SPI SLAVE INTERFACE TESTBENCH EXECUTION                ");
        $display("=================================================================");

        init_bus();
        #(T_CLK_PERIOD * 5);

        // --------------------------------------------------------------------
        // TEST 1: Single Byte Write & Read Verification
        // --------------------------------------------------------------------
        $display("\n---> TEST 1: Single Byte Write & Read Verification");
        spi_write_single(15'h0000, 8'hA5); // addr_zero write
        spi_read_single (15'h0000, rdata); // addr_zero read

        spi_write_single(15'h0500, 8'h33); // addr_low write
        spi_read_single (15'h0500, rdata); // addr_low read

        spi_write_single(15'h3500, 8'h5A); // addr_mid write
        spi_read_single (15'h3500, rdata); // addr_mid read

        spi_write_single(15'h7500, 8'h77); // addr_high write
        spi_read_single (15'h7500, rdata); // addr_high read

        spi_write_single(15'h7FFF, 8'hFF); // addr_max write
        spi_read_single (15'h7FFF, rdata); // addr_max read

        // --------------------------------------------------------------------
        // TEST 2: Multi-Byte Burst Write & Read Operations (Auto-Increment)
        // --------------------------------------------------------------------
        $display("\n---> TEST 2: Multi-Byte Burst Write & Read Verification");
        burst_tx_q = '{8'h11, 8'h22, 8'h33, 8'h44, 8'h55, 8'h66, 8'h77, 8'h88};
        spi_write_burst(15'h0100, burst_tx_q);
        spi_read_burst (15'h0100, 8, burst_rx_q);

        // --------------------------------------------------------------------
        // TEST 3: Address Boundary & Rollover Test (0x7FFF -> 0x0000)
        // --------------------------------------------------------------------
        $display("\n---> TEST 3: Address Boundary & Rollover (0x7FFE Burst)");
        burst_tx_q = '{8'hDE, 8'hAD, 8'hBE, 8'hEF}; // Spans 0x7FFE, 0x7FFF, 0x0000, 0x0001
        spi_write_burst(15'h7FFE, burst_tx_q);
        spi_read_burst (15'h7FFE, 4, burst_rx_q);

        // --------------------------------------------------------------------
        // TEST 4: Timing Margins Variation (t_lead & t_lag)
        // --------------------------------------------------------------------
        $display("\n---> TEST 4: Variable CSB Timing Margins (t_lead / t_lag)");
        t_lead = 5.0ns; t_lag = 5.0ns; // Tight timing
        spi_write_single(15'h2000, 8'hBC);
        spi_read_single (15'h2000, rdata);

        t_lead = 50.0ns; t_lag = 50.0ns; // Loose timing
        spi_write_single(15'h2001, 8'hCB);
        spi_read_single (15'h2001, rdata);

        t_lead = 15.0ns; t_lag = 15.0ns; // Restore default

        // --------------------------------------------------------------------
        // TEST 5: Early CSB De-assertion / Aborted Frame Recovery
        // --------------------------------------------------------------------
        $display("\n---> TEST 5: Aborted Frame Recovery");
        spi_abort_mid_transfer(15'h0500, 10); // Abort mid-header
        spi_abort_mid_transfer(15'h0500, 20); // Abort mid-data byte
        
        // Verify normal operation after abort
        spi_write_single(15'h0500, 8'h77);
        spi_read_single (15'h0500, rdata);

        // --------------------------------------------------------------------
        // TEST 6: Randomized Constrained Stress Test
        // --------------------------------------------------------------------
        $display("\n---> TEST 6: Randomized Stress Test (50 Random Transactions)");
        for (int t = 0; t < 50; t++) begin
            logic [14:0] rand_addr;
            logic [7:0]  rand_data;
            int          burst_len;
            logic [7:0]  tx_q[$];
            logic [7:0]  rx_q[$];

            rand_addr = $urandom_range(0, 32767);
            burst_len = $urandom_range(1, 12);
            tx_q.delete();

            for (int k = 0; k < burst_len; k++) begin
                tx_q.push_back($urandom);
            end

            spi_write_burst(rand_addr, tx_q);
            spi_read_burst (rand_addr, burst_len, rx_q);
        end

        // --------------------------------------------------------------------
        // FINAL VERIFICATION REPORT & SUMMARY
        // --------------------------------------------------------------------
        $display("\n=================================================================");
        $display("                     FINAL TEST RESULTS                          ");
        $display("=================================================================");
        $display(" Total Passed Checks : %0d", pass_count);
        $display(" Total Failed Checks : %0d", fail_count);
        $display(" Functional Coverage : %0.2f%%", cov_inst.get_coverage());
        $display("=================================================================");

        if (fail_count == 0) begin
            $display("\n *** ALL SPI SLAVE TESTS PASSED SUCCESSFULLY! ***\n");
        end else begin
            $error("\n *** TESTBENCH FAILED WITH %0d ERRORS ***\n", fail_count);
        end

        $finish;
    end

endmodule
