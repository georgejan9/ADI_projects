// ============================================================================
// Module Name  : spi_slave_top
// Description  : Top-level module integrating SPI Slave Controller and
//                32768 x 8-bit Register Map as defined in assignment spec.
// ============================================================================

`timescale 1ns / 1ps

module spi_slave_top #(
    parameter int ADDR_WIDTH = 15,
    parameter int DATA_WIDTH = 8,
    parameter int DEPTH      = 32768
)(
    input  logic csb,     // Chip Select (Active Low)
    input  logic sclk,    // Serial Clock
    input  logic sdi,     // Serial Data Input
    output logic sdo,     // Serial Data Output
    output logic sdo_oe   // SDO Output Enable
);

    // Internal Interface Signals
    logic [ADDR_WIDTH-1:0] addr;
    logic                  wr_en;
    logic [DATA_WIDTH-1:0] wr_data;
    logic [DATA_WIDTH-1:0] rd_data;

    // Instantiate SPI Slave Controller
    spi_slave #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH)
    ) u_spi_slave (
        .csb     (csb),
        .sclk    (sclk),
        .sdi     (sdi),
        .sdo     (sdo),
        .sdo_oe  (sdo_oe),
        .addr    (addr),
        .wr_en   (wr_en),
        .wr_data (wr_data),
        .rd_data (rd_data)
    );

    // Instantiate Register Map (32768 x 8-bit)
    // Synchronous write on falling edge of SCLK when wr_en is active
    register_map #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH     (DEPTH)
    ) u_register_map (
        .clk     (sclk),
        .rst_n   (!csb),   // Active-low reset when CSB is high
        .addr    (addr),
        .wr_en   (wr_en),
        .wr_data (wr_data),
        .rd_data (rd_data)
    );

endmodule
