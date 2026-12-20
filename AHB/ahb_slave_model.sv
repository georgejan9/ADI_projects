// ============================================================================
// File: ahb_slave_model.sv
// Description: Behavioral AHB-Lite Slave Memory Model for Verification
// Standard: ARM AMBA 3 AHB-Lite Protocol Specification (ARM IHI 0033A)
// ============================================================================

module ahb_slave_model #(
    parameter int ADDR_WIDTH = 32,
    parameter int DATA_WIDTH = 32,
    parameter int MEM_SIZE   = 4096
)(
    input  logic                  HCLK,
    input  logic                  HRESETn,

    // AHB Master to Slave Signals
    input  logic                  HSEL,
    input  logic [ADDR_WIDTH-1:0] HADDR,
    input  logic [1:0]            HTRANS,
    input  logic                  HWRITE,
    input  logic [2:0]            HSIZE,
    input  logic [2:0]            HBURST,
    input  logic [DATA_WIDTH-1:0] HWDATA,
    input  logic                  HREADY,

    // AHB Slave to Master Response Signals
    output logic                  HREADYOUT,
    output logic                  HRESP,
    output logic [DATA_WIDTH-1:0] HRDATA,

    // Test Control Signals
    input  logic [3:0]            cfg_wait_states, // Number of wait states to insert
    input  logic                  cfg_inject_error // Force ERROR response on next transfer
);

    localparam logic [1:0] TR_IDLE   = 2'b00;
    localparam logic [1:0] TR_BUSY   = 2'b01;
    localparam logic [1:0] TR_NONSEQ = 2'b10;
    localparam logic [1:0] TR_SEQ    = 2'b11;

    // Memory Array (Byte addressable)
    logic [7:0] mem [0:MEM_SIZE-1];

    // Address Phase Registers
    logic                  latch_active;
    logic [ADDR_WIDTH-1:0] latch_addr;
    logic                  latch_write;
    logic [2:0]            latch_size;

    // Wait State & Error Response Counters
    logic [3:0] wait_cnt;
    logic       error_phase_2;

    // ------------------------------------------------------------------------
    // Address Phase Latching & Control FSM
    // ------------------------------------------------------------------------
    always_ff @(posedge HCLK or negedge HRESETn) begin
        if (!HRESETn) begin
            latch_active   <= 1'b0;
            latch_addr     <= '0;
            latch_write    <= 1'b0;
            latch_size     <= '0;
            wait_cnt       <= '0;
            error_phase_2  <= 1'b0;
        end else begin
            if (error_phase_2) begin
                // Cycle 2 of ERROR complete, return to normal operation
                error_phase_2 <= 1'b0;
                latch_active  <= 1'b0;
            end else if (HRESP == 1'b1 && HREADYOUT == 1'b0) begin
                // Transitioning from Cycle 1 to Cycle 2 of ERROR response
                error_phase_2 <= 1'b1;
            end else if (HREADYOUT) begin
                // Sample address phase when previous transfer completes
                if (HSEL && (HTRANS == TR_NONSEQ || HTRANS == TR_SEQ)) begin
                    latch_active <= 1'b1;
                    latch_addr   <= HADDR;
                    latch_write  <= HWRITE;
                    latch_size   <= HSIZE;
                    wait_cnt     <= cfg_wait_states;
                end else begin
                    latch_active <= 1'b0;
                    wait_cnt     <= '0;
                end
            end else begin
                // Transfer extended by wait states
                if (wait_cnt > 0) begin
                    wait_cnt <= wait_cnt - 1'b1;
                end
            end
        end
    end

    // ------------------------------------------------------------------------
    // Memory Write Operations (Synchronous Data Phase)
    // ------------------------------------------------------------------------
    always_ff @(posedge HCLK) begin
        if (latch_active && latch_write && HREADYOUT && !HRESP) begin
            case (latch_size)
                3'b000: begin // Byte
                    mem[latch_addr] <= HWDATA[7:0];
                    $display("   [SLAVE WRITE] Byte at 0x%08h = 0x%02h", latch_addr, HWDATA[7:0]);
                end
                3'b001: begin // Halfword
                    mem[latch_addr]   <= HWDATA[7:0];
                    mem[latch_addr+1] <= HWDATA[15:8];
                    $display("   [SLAVE WRITE] Halfword at 0x%08h = 0x%04h", latch_addr, HWDATA[15:0]);
                end
                3'b010: begin // Word
                    mem[latch_addr]   <= HWDATA[7:0];
                    mem[latch_addr+1] <= HWDATA[15:8];
                    mem[latch_addr+2] <= HWDATA[23:16];
                    mem[latch_addr+3] <= HWDATA[31:24];
                    $display("   [SLAVE WRITE] Word at 0x%08h = 0x%08h", latch_addr, HWDATA);
                end
                default: ;
            endcase
        end
    end

    // ------------------------------------------------------------------------
    // Memory Read Operations (Combinational Read Data Output)
    // ------------------------------------------------------------------------
    always_comb begin
        HRDATA = '0;
        if (latch_active && !latch_write) begin
            case (latch_size)
                3'b000: begin // Byte
                    HRDATA[7:0] = mem[latch_addr];
                end
                3'b001: begin // Halfword
                    HRDATA[7:0]  = mem[latch_addr];
                    HRDATA[15:8] = mem[latch_addr+1];
                end
                3'b010: begin // Word
                    HRDATA[7:0]   = mem[latch_addr];
                    HRDATA[15:8]  = mem[latch_addr+1];
                    HRDATA[23:16] = mem[latch_addr+2];
                    HRDATA[31:24] = mem[latch_addr+3];
                end
                default: ;
            endcase
        end
    end

    // ------------------------------------------------------------------------
    // HREADYOUT & HRESP Response Signal Generation
    // ------------------------------------------------------------------------
    always_comb begin
        if (cfg_inject_error && latch_active) begin
            if (!error_phase_2) begin
                // Cycle 1 of ERROR response: HRESP=1, HREADYOUT=0
                HRESP     = 1'b1;
                HREADYOUT = 1'b0;
            end else begin
                // Cycle 2 of ERROR response: HRESP=1, HREADYOUT=1
                HRESP     = 1'b1;
                HREADYOUT = 1'b1;
            end
        end else if (latch_active && wait_cnt > 0) begin
            // Wait State insertion
            HRESP     = 1'b0;
            HREADYOUT = 1'b0;
        end else begin
            // Normal OKAY completion
            HRESP     = 1'b0;
            HREADYOUT = 1'b1;
        end
    end

endmodule
