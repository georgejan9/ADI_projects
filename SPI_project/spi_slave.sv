// ============================================================================
// Module Name  : spi_slave
// Description  : 4-Wire SPI Slave Controller (CSB, SCLK, SDI, SDO)
//                Supports 16-bit header (1-bit R/W + 15-bit address),
//                8-bit single/burst read and write operations with auto-increment.
//                Combinational read interface with 0.5 SCLK cycle turnaround.
// ============================================================================

`timescale 1ns / 1ps

module spi_slave #(
    parameter int ADDR_WIDTH = 15,
    parameter int DATA_WIDTH = 8
)(
    // SPI Bus Interface
    input  logic                  csb,      // Active-low Chip Select
    input  logic                  sclk,     // Serial Clock
    input  logic                  sdi,      // Serial Data In (Master -> Slave)
    output logic                  sdo,      // Serial Data Out (Slave -> Master)
    output logic                  sdo_oe,   // SDO Output Enable (High when driving)

    // Register Map Interface
    output logic [ADDR_WIDTH-1:0] addr,     // Register Map Target Address
    output logic                  wr_en,    // Register Map Write Enable Pulse
    output logic [DATA_WIDTH-1:0] wr_data,  // Write Data to Register Map
    input  logic [DATA_WIDTH-1:0] rd_data   // Combinational Read Data from Register Map
);

    // State Encoding
    typedef enum logic [1:0] {
        STATE_HEADER = 2'b00,
        STATE_WRITE  = 2'b01,
        STATE_READ   = 2'b10
    } state_t;

    state_t state;

    // Internal Registers
    logic [15:0]           header_shift;
    logic [ADDR_WIDTH-1:0] curr_addr;
    logic                  r_nw;             // 1 = Read, 0 = Write
    logic [3:0]            header_bit_cnt;   // 0 to 15
    logic [2:0]            rx_bit_cnt;       // 0 to 7
    logic [2:0]            tx_bit_cnt;       // 0 to 7
    logic [DATA_WIDTH-1:0] rx_byte;
    logic [DATA_WIDTH-1:0] tx_shift;
    logic                  sdo_reg;
    logic                  first_read_byte;

    // SDO Tri-state Control
    assign sdo = (sdo_oe && !csb) ? sdo_reg : 1'bz;

    // Target Address to Register Map
    assign addr = curr_addr;

    // ------------------------------------------------------------------------
    // Pos-edge SCLK Logic: Header decoding, Write sampling, Read addr inc
    // ------------------------------------------------------------------------
    always_ff @(posedge sclk or posedge csb) begin
        if (csb) begin
            state           <= STATE_HEADER;
            header_shift    <= '0;
            header_bit_cnt  <= '0;
            rx_bit_cnt      <= '0;
            rx_byte         <= '0;
            curr_addr       <= '0;
            r_nw            <= 1'b0;
            wr_en           <= 1'b0;
            wr_data         <= '0;
            sdo_oe          <= 1'b0;
            first_read_byte <= 1'b0;
        end else begin
            case (state)
                STATE_HEADER: begin
                    wr_en <= 1'b0;
                    header_shift <= {header_shift[14:0], sdi};
                    
                    if (header_bit_cnt == 4'd15) begin
                        // 16 bits complete: bit[15] = R/W, bit[14:0] = Address
                        logic        incoming_rnw;
                        logic [14:0] incoming_addr;

                        incoming_rnw  = header_shift[14]; // Bit 15 is header_shift[14]
                        incoming_addr = {header_shift[13:0], sdi};

                        r_nw      <= incoming_rnw;
                        curr_addr <= incoming_addr;

                        if (incoming_rnw) begin
                            // READ MODE
                            state           <= STATE_READ;
                            sdo_oe          <= 1'b1;
                            first_read_byte <= 1'b1;
                        end else begin
                            // WRITE MODE
                            state      <= STATE_WRITE;
                            sdo_oe     <= 1'b0;
                            rx_bit_cnt <= '0;
                        end
                    end else begin
                        header_bit_cnt <= header_bit_cnt + 1'b1;
                    end
                end

                STATE_WRITE: begin
                    rx_byte <= {rx_byte[6:0], sdi};
                    if (rx_bit_cnt == 3'd7) begin
                        wr_data    <= {rx_byte[6:0], sdi};
                        wr_en      <= 1'b1;
                        rx_bit_cnt <= '0;
                    end else begin
                        wr_en      <= 1'b0;
                        rx_bit_cnt <= rx_bit_cnt + 1'b1;
                    end
                end

                STATE_READ: begin
                    wr_en <= 1'b0;
                    // Auto-increment address for burst read after full byte transmitted
                    if (!first_read_byte && tx_bit_cnt == 3'd0) begin
                        curr_addr <= curr_addr + 1'b1;
                    end
                end

                default: state <= STATE_HEADER;
            endcase
        end
    end

    // ------------------------------------------------------------------------
    // Neg-edge SCLK Logic: SDO driving (Read) & Write pulse de-assertion
    // ------------------------------------------------------------------------
    always_ff @(negedge sclk or posedge csb) begin
        if (csb) begin
            tx_shift   <= '0;
            tx_bit_cnt <= '0;
            sdo_reg    <= 1'b0;
        end else begin
            case (state)
                STATE_HEADER: begin
                    sdo_reg    <= 1'b0;
                    tx_bit_cnt <= '0;
                end

                STATE_READ: begin
                    if (first_read_byte) begin
                        // 16th negedge: half a clock cycle after 16th posedge header completion
                        // Drive D7 (MSB) of Byte 0 combinationally from rd_data
                        sdo_reg         <= rd_data[7];
                        tx_shift        <= rd_data;
                        tx_bit_cnt      <= 3'd1;
                        first_read_byte <= 1'b0;
                    end else if (tx_bit_cnt == 3'd0) begin
                        // Burst boundary reached: curr_addr incremented at preceding posedge
                        // Load next byte and drive D7
                        sdo_reg    <= rd_data[7];
                        tx_shift   <= rd_data;
                        tx_bit_cnt <= 3'd1;
                    end else begin
                        sdo_reg    <= tx_shift[7 - tx_bit_cnt];
                        tx_bit_cnt <= tx_bit_cnt + 1'b1;
                    end
                end

                STATE_WRITE: begin
                    if (wr_en) begin
                        wr_en     <= 1'b0;
                        curr_addr <= curr_addr + 1'b1; // Auto-increment address for burst write
                    end
                end

                default: ;
            endcase
        end
    end

endmodule
