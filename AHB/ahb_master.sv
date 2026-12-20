// ============================================================================
// File: ahb_master.sv
// Description: AMBA 3 AHB-Lite Master Module in SystemVerilog
// Standard: ARM AMBA 3 AHB-Lite Protocol Specification (ARM IHI 0033A)
// ============================================================================

module ahb_master #(
    parameter int ADDR_WIDTH = 32,
    parameter int DATA_WIDTH = 32
)(
    // Global Clock & Reset
    input  logic                  HCLK,
    input  logic                  HRESETn,

    // AHB-Lite Bus Master Interface (Outputs)
    output logic [ADDR_WIDTH-1:0] HADDR,
    output logic [1:0]            HTRANS,
    output logic                  HWRITE,
    output logic [2:0]            HSIZE,
    output logic [2:0]            HBURST,
    output logic [3:0]            HPROT,
    output logic                  HMASTLOCK,
    output logic [DATA_WIDTH-1:0] HWDATA,

    // AHB-Lite Bus Master Interface (Inputs)
    input  logic                  HREADY,
    input  logic                  HRESP,
    input  logic [DATA_WIDTH-1:0] HRDATA,

    // User / Controller Command Interface
    input  logic                  req_start,    // Pulse to start a transaction
    input  logic                  req_write,    // 1 = Write, 0 = Read
    input  logic [ADDR_WIDTH-1:0] req_addr,     // Starting address
    input  logic [2:0]            req_size,     // 000: Byte, 001: Halfword, 010: Word
    input  logic [2:0]            req_burst,    // 000: SINGLE, 001: INCR, 010: WRAP4, 011: INCR4, 100: WRAP8, 101: INCR8, 110: WRAP16, 111: INCR16
    input  logic [3:0]            req_len,      // Number of beats for INCR burst (1 to 16)
    input  logic                  req_lock,     // Locked sequence indicator
    input  logic [DATA_WIDTH-1:0] tx_data,      // User write data
    output logic                  tx_ready,     // Master ready for user write data
    output logic                  rx_valid,     // Master output read data valid
    output logic [DATA_WIDTH-1:0] rx_data,      // Master output read data
    output logic                  busy,         // Transaction in progress
    output logic                  done,         // Transaction completed successfully
    output logic                  error         // Transaction completed with error
);

    // ------------------------------------------------------------------------
    // HTRANS Encodings
    // ------------------------------------------------------------------------
    typedef enum logic [1:0] {
        TR_IDLE   = 2'b00,
        TR_BUSY   = 2'b01,
        TR_NONSEQ = 2'b10,
        TR_SEQ    = 2'b11
    } htrans_e;

    // ------------------------------------------------------------------------
    // HBURST Encodings
    // ------------------------------------------------------------------------
    localparam logic [2:0] BURST_SINGLE = 3'b000;
    localparam logic [2:0] BURST_INCR   = 3'b001;
    localparam logic [2:0] BURST_WRAP4  = 3'b010;
    localparam logic [2:0] BURST_INCR4  = 3'b011;
    localparam logic [2:0] BURST_WRAP8  = 3'b100;
    localparam logic [2:0] BURST_INCR8  = 3'b101;
    localparam logic [2:0] BURST_WRAP16 = 3'b110;
    localparam logic [2:0] BURST_INCR16 = 3'b111;

    // ------------------------------------------------------------------------
    // FSM States
    // ------------------------------------------------------------------------
    typedef enum logic [2:0] {
        ST_IDLE,         // Idle state, waiting for req_start
        ST_ADDR_FIRST,   // Driving NONSEQ address phase
        ST_BURST_SEQ,    // Driving SEQ address phase for remaining beats
        ST_DATA_LAST,    // Waiting for final data phase completion
        ST_ERROR_2ND     // Handling 2nd cycle of 2-cycle ERROR response
    } state_e;

    state_e state, next_state;

    // Internal Registers for Transaction Control
    logic [ADDR_WIDTH-1:0] addr_reg;
    logic                  write_reg;
    logic [2:0]            size_reg;
    logic [2:0]            burst_reg;
    logic                  lock_reg;
    logic [4:0]            addr_beats_rem; // Remaining address beats to issue
    logic [4:0]            data_beats_rem; // Remaining data beats to complete

    // Data Phase Pipeline Registers
    logic                  data_phase_active;
    logic                  data_phase_write;
    logic [DATA_WIDTH-1:0] write_data_reg;

    // ------------------------------------------------------------------------
    // Address Calculation Function
    // ------------------------------------------------------------------------
    function automatic [ADDR_WIDTH-1:0] calc_next_addr(
        input [ADDR_WIDTH-1:0] current_addr,
        input [2:0]            size,
        input [2:0]            burst
    );
        logic [ADDR_WIDTH-1:0] incr;
        logic [ADDR_WIDTH-1:0] mask;
        incr = (1 << size);

        case (burst)
            BURST_WRAP4: begin
                mask = (incr * 4) - 1;
                calc_next_addr = (current_addr & ~mask) | ((current_addr + incr) & mask);
            end
            BURST_WRAP8: begin
                mask = (incr * 8) - 1;
                calc_next_addr = (current_addr & ~mask) | ((current_addr + incr) & mask);
            end
            BURST_WRAP16: begin
                mask = (incr * 16) - 1;
                calc_next_addr = (current_addr & ~mask) | ((current_addr + incr) & mask);
            end
            default: begin // SINGLE, INCR, INCR4, INCR8, INCR16
                calc_next_addr = current_addr + incr;
            end
        endcase
    endfunction

    // ------------------------------------------------------------------------
    // Total Beat Count Helper
    // ------------------------------------------------------------------------
    function automatic [4:0] get_total_beats(
        input [2:0] burst,
        input [3:0] len
    );
        case (burst)
            BURST_SINGLE: get_total_beats = 5'd1;
            BURST_WRAP4, 
            BURST_INCR4:  get_total_beats = 5'd4;
            BURST_WRAP8, 
            BURST_INCR8:  get_total_beats = 5'd8;
            BURST_WRAP16, 
            BURST_INCR16: get_total_beats = 5'd16;
            BURST_INCR:   get_total_beats = (len == 4'd0) ? 5'd1 : {1'b0, len};
            default:      get_total_beats = 5'd1;
        endcase
    endfunction

    // ------------------------------------------------------------------------
    // FSM State & Output Logic
    // ------------------------------------------------------------------------
    always_ff @(posedge HCLK or negedge HRESETn) begin
        if (!HRESETn) begin
            state             <= ST_IDLE;
            addr_reg          <= '0;
            write_reg         <= 1'b0;
            size_reg          <= '0;
            burst_reg         <= '0;
            lock_reg          <= 1'b0;
            addr_beats_rem    <= '0;
            data_beats_rem    <= '0;
            data_phase_active <= 1'b0;
            data_phase_write  <= 1'b0;
            write_data_reg    <= '0;
            done              <= 1'b0;
            error             <= 1'b0;
        end else begin
            // Default pulse outputs
            done  <= 1'b0;
            error <= 1'b0;

            case (state)
                ST_IDLE: begin
                    error <= 1'b0;
                    if (req_start) begin
                        addr_reg          <= req_addr;
                        write_reg         <= req_write;
                        size_reg          <= req_size;
                        burst_reg         <= req_burst;
                        lock_reg          <= req_lock;
                        addr_beats_rem    <= get_total_beats(req_burst, req_len) - 1'b1;
                        data_beats_rem    <= get_total_beats(req_burst, req_len);
                        data_phase_active <= 1'b0;
                        write_data_reg    <= tx_data;
                        state             <= ST_ADDR_FIRST;
                    end
                end

                ST_ADDR_FIRST: begin
                    if (HREADY) begin
                        data_phase_active <= 1'b1;
                        data_phase_write  <= write_reg;
                        data_beats_rem    <= data_beats_rem - 1'b1;

                        if (addr_beats_rem > 0) begin
                            addr_reg       <= calc_next_addr(addr_reg, size_reg, burst_reg);
                            addr_beats_rem <= addr_beats_rem - 1'b1;
                            // Keep write_data_reg as beat 0 data for beat 0 data phase
                            state          <= ST_BURST_SEQ;
                        end else begin
                            state          <= ST_DATA_LAST;
                        end
                    end
                end

                ST_BURST_SEQ: begin
                    // Handle Error Response from slave during previous address/data phase
                    if (HRESP == 1'b1) begin
                        // 1st cycle of ERROR response detected
                        state <= ST_ERROR_2ND;
                    end else if (HREADY) begin
                        data_beats_rem <= data_beats_rem - 1'b1;
                        write_data_reg <= tx_data; // Advance to next beat's write data

                        if (addr_beats_rem > 0) begin
                            addr_reg       <= calc_next_addr(addr_reg, size_reg, burst_reg);
                            addr_beats_rem <= addr_beats_rem - 1'b1;
                            state          <= ST_BURST_SEQ;
                        end else begin
                            state          <= ST_DATA_LAST;
                        end
                    end
                end

                ST_DATA_LAST: begin
                    if (HRESP == 1'b1) begin
                        // 1st cycle of ERROR response detected
                        state <= ST_ERROR_2ND;
                    end else if (HREADY) begin
                        data_beats_rem    <= '0;
                        data_phase_active <= 1'b0;
                        done              <= 1'b1;
                        state             <= ST_IDLE;
                    end
                end

                ST_ERROR_2ND: begin
                    // 2nd cycle of ERROR response (HREADY is driven HIGH by slave)
                    if (HREADY) begin
                        data_phase_active <= 1'b0;
                        error             <= 1'b1;
                        state             <= ST_IDLE;
                    end
                end

                default: state <= ST_IDLE;
            endcase
        end
    end

    // ------------------------------------------------------------------------
    // Combinational Output Assignments to AHB Bus & User Interface
    // ------------------------------------------------------------------------
    always_comb begin
        // AHB Address & Control Defaults
        HADDR     = addr_reg;
        HWRITE    = write_reg;
        HSIZE     = size_reg;
        HBURST    = burst_reg;
        HPROT     = 4'b0011; // Standard Data, Privileged, Non-bufferable, Non-cacheable
        HMASTLOCK = lock_reg;
        HTRANS    = TR_IDLE;

        case (state)
            ST_IDLE: begin
                HTRANS = TR_IDLE;
            end

            ST_ADDR_FIRST: begin
                HTRANS = TR_NONSEQ;
            end

            ST_BURST_SEQ: begin
                if (HRESP == 1'b1) begin
                    HTRANS = TR_IDLE; // Cancel pending transfer on 1st cycle of ERROR
                end else begin
                    HTRANS = TR_SEQ;
                end
            end

            ST_DATA_LAST: begin
                HTRANS = TR_IDLE;
            end

            ST_ERROR_2ND: begin
                HTRANS = TR_IDLE; // Must be IDLE during 2nd cycle of ERROR
            end

            default: HTRANS = TR_IDLE;
        endcase
    end

    // HWDATA is driven during the data phase of write transfers
    assign HWDATA = write_data_reg;

    // User Interface Status Signals
    assign busy     = (state != ST_IDLE);
    assign tx_ready = (state == ST_BURST_SEQ && HREADY);
    assign rx_valid = data_phase_active && !data_phase_write && HREADY && (HRESP == 1'b0);
    assign rx_data  = HRDATA;

endmodule
