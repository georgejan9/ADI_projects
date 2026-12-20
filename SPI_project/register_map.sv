// ============================================================================
// Module Name  : register_map
// Description  : Register Map for SPI Slave Interface
//                Depth: 2^15 = 32768 entries, Width: 8 bits
//                Combinational Read, Synchronous Write on falling clock edge.
// ============================================================================

`timescale 1ns / 1ps

module register_map #(
    parameter int ADDR_WIDTH = 15,
    parameter int DATA_WIDTH = 8,
    parameter int DEPTH      = 32768
)(
    input  logic                  clk,      // Write Clock (e.g., SCLK)
    input  logic                  rst_n,    // Active-low Reset
    input  logic [ADDR_WIDTH-1:0] addr,     // 15-bit Register Address
    input  logic                  wr_en,    // Write Enable
    input  logic [DATA_WIDTH-1:0] wr_data,  // 8-bit Write Data
    output logic [DATA_WIDTH-1:0] rd_data   // 8-bit Combinational Read Data
);

    // Memory array
    logic [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Combinational Read Path
    // Allows half-clock period turnaround for SPI Slave read transactions
    assign rd_data = mem[addr];

    // Synchronous Write Path on falling edge of clk (SCLK)
    always_ff @(negedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // Memory contents preserved across transactions
        end else if (wr_en) begin
            mem[addr] <= wr_data;
        end
    end

    // Direct Access Tasks for Verification Environment
    task automatic write_mem(input logic [ADDR_WIDTH-1:0] target_addr, input logic [DATA_WIDTH-1:0] data);
        mem[target_addr] = data;
    endtask

    task automatic read_mem(input logic [ADDR_WIDTH-1:0] target_addr, output logic [DATA_WIDTH-1:0] data);
        data = mem[target_addr];
    endtask

endmodule
