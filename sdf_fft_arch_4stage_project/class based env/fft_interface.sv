//=====================================================================
// fft_interface.sv
//
// SystemVerilog interface that bundles all DUT signals for the SDF FFT.
// Used by the driver and monitor to interact with the DUT through a
// virtual interface handle.
`timescale 1ns / 1ps

interface fft_if #(
    parameter int N      = 16,
    parameter int X_INT  = 2,
    parameter int X_FRAC = 8,
    parameter int Y_INT  = 4,
    parameter int Y_FRAC = 7
) (
    input logic clk,
    input logic rst_n
);

    localparam int X_WL = X_INT + X_FRAC + 1;
    localparam int Y_WL = Y_INT + Y_FRAC + 1;

    // ---- DUT input signals ----
    logic                     en;
    logic signed [X_WL-1:0]  din_re;
    logic signed [X_WL-1:0]  din_im;

    // ---- DUT output signals ----
    logic signed [Y_WL-1:0]  dout_re [0:N-1];
    logic signed [Y_WL-1:0]  dout_im [0:N-1];
    logic                     dout_valid;

    // ---- Clocking blocks ----

    // Driver drives inputs on the next rising edge
    clocking drv_cb @(posedge clk);
        default input #1step output #1;
        output en, din_re, din_im;
        input  dout_valid;
    endclocking

    // Monitor samples outputs after setup time
    clocking mon_cb @(posedge clk);
        default input #1step output #1;
        input en, din_re, din_im;
        input dout_re, dout_im, dout_valid;
    endclocking

    // ---- Modports ----
    modport DRV (clocking drv_cb, input clk, rst_n);
    modport MON (clocking mon_cb, input clk, rst_n);

endinterface
