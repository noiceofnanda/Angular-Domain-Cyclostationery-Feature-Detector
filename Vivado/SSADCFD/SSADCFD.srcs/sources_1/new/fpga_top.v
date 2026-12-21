`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 01.05.2026 02:10:57
// Design Name: 
// Module Name: fpga_top
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

module fpga_top (
    input  wire clk,              // L16  - 125 MHz single-ended SRCC
    input  wire rst,              // D19  - BTN0 (active HIGH)
    input  wire en,               // G15  - SW0

    output wire detection_result, // M14  - LED0
    output wire detection_done,   // M15  - LED1
    output wire heartbeat,        // G14  - LED2
    output wire feed_done_led     // D18  - LED3
    // debug_total_cnt / debug_sector_cnt intentionally NOT ports.
    // Read them via the VIO instance below.
);

    // ----------------------------------------------------------------
    // Synchronizers
    // ----------------------------------------------------------------
    wire s_rst_in, s_en_in;

    reg rst_d1, rst_d2;
    always @(posedge clk) begin
        rst_d1 <= rst;
        rst_d2 <= rst_d1;
    end
    assign s_rst_in = rst_d2;

    reg en_d1, en_d2;
    always @(posedge clk) begin
        if (s_rst_in) begin en_d1 <= 0; en_d2 <= 0; end
        else          begin en_d1 <= en; en_d2 <= en_d1; end
    end
    assign s_en_in = en_d2;

    // ----------------------------------------------------------------
    // Heartbeat  (~1 Hz at 125 MHz, bit 26 of 27-bit counter)
    // ----------------------------------------------------------------
    reg [26:0] hb_cnt;
    always @(posedge clk)
        hb_cnt <= s_rst_in ? 27'd0 : hb_cnt + 1;
    assign heartbeat = hb_cnt[26];

    // ----------------------------------------------------------------
    // Block-RAM ROM  (noise_test.mem loaded at synthesis)
    // ----------------------------------------------------------------
    localparam MEM_DEPTH  = 25600;
    localparam ADDR_WIDTH = 15;

    wire [ADDR_WIDTH-1:0] addr;
    wire [19:0]           rom_dout;

    sample_rom #(
        .MEM_DEPTH(MEM_DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(20),
        .MEM_FILE  ("ofdm_out.mem")
    ) u_rom (
        .clk (clk),
        .addr(addr),
        .dout(rom_dout)
    );

    // ----------------------------------------------------------------
    // Sample feeder
    // ----------------------------------------------------------------
    wire signed [9:0] real_in, imag_in;
    wire              sample_valid, feed_done_w;

    sample_feeder #(
        .MEM_DEPTH(MEM_DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) u_feeder (
        .clk           (clk),
        .rst           (s_rst_in),
        .en            (s_en_in),
        .detection_done(detection_done),
        .rom_dout      (rom_dout),
        .addr_out      (addr),
        .real_out      (real_in),
        .imag_out      (imag_in),
        .sample_valid  (sample_valid),
        .feed_done     (feed_done_w)
    );
    assign feed_done_led = feed_done_w;

    // ----------------------------------------------------------------
    // ADCFD core
    // ----------------------------------------------------------------
    wire [31:0] debug_total_cnt;
    wire [31:0] debug_sector_cnt;

    top_adcfd #(
        .N_CP      (16),
        .N_D       (64),
        .N_SS      (5120),
        .ETA_HP    (1600),
        .ANG_WIDTH (8),
        .CORDIC_STG(8)
    ) u_dut (
        .clk             (clk),
        .rst             (s_rst_in),
        .en              (s_en_in),
        .real_in         (real_in),
        .imag_in         (imag_in),
        .sample_valid    (sample_valid),
        .detection_result(detection_result),
        .detection_done  (detection_done),
        .debug_total_cnt (debug_total_cnt),
        .debug_sector_cnt(debug_sector_cnt)
    );

    (* mark_debug = "true" *) wire [31:0] dbg_total  = debug_total_cnt;
    (* mark_debug = "true" *) wire [31:0] dbg_sector = debug_sector_cnt;

endmodule


// ============================================================================
// sample_rom
// ============================================================================
module sample_rom #(
    parameter MEM_DEPTH  = 25600,
    parameter ADDR_WIDTH = 15,
    parameter DATA_WIDTH = 20,
    parameter MEM_FILE   = "ofdm_out.mem"
)(
    input  wire                  clk,
    input  wire [ADDR_WIDTH-1:0] addr,
    output reg  [DATA_WIDTH-1:0] dout
);
    (* rom_style = "block" *)
    reg [DATA_WIDTH-1:0] mem [0:MEM_DEPTH-1];
    initial begin
        $readmemh(MEM_FILE, mem);
    end

    always @(posedge clk)
        dout <= mem[addr];
endmodule


// ============================================================================
// sample_feeder
// ============================================================================
module sample_feeder #(
    parameter MEM_DEPTH  = 25600,
    parameter ADDR_WIDTH = 15
)(
    input  wire                  clk,
    input  wire                  rst,
    input  wire                  en,
    input  wire                  detection_done,
    input  wire [19:0]           rom_dout,
    output reg  [ADDR_WIDTH-1:0] addr_out,
    output reg  signed [9:0]     real_out,
    output reg  signed [9:0]     imag_out,
    output reg                   sample_valid,
    output reg                   feed_done
);
    reg valid_d;
    always @(posedge clk) begin
        if (rst) begin
            addr_out     <= 0;
            valid_d      <= 0;
            real_out     <= 0;
            imag_out     <= 0;
            sample_valid <= 0;
            feed_done    <= 0;
        end else begin
            if (en && !detection_done && !feed_done) begin
                valid_d <= 1;
                if (addr_out == MEM_DEPTH - 1) feed_done <= 1;
                else                            addr_out  <= addr_out + 1;
            end else begin
                valid_d <= 0;
            end
            sample_valid <= valid_d;
            real_out     <= $signed(rom_dout[19:10]);
            imag_out     <= $signed(rom_dout[9:0]);
        end
    end
endmodule

