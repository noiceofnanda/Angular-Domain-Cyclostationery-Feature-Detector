`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 08.03.2026 16:43:07
// Design Name: 
// Module Name: threshold_comparator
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

module uniform_test #(
    parameter N_SS      = 5120,
    parameter ETA_HP    = 1362,
    parameter ANG_WIDTH = 8
)(
    input  wire clk, rst, en,
    input  wire signed [ANG_WIDTH-1:0] total_phase,
    input  wire                        total_valid,
    output reg  detection_result,
    output reg  detection_done,
    output wire [31:0] debug_total_cnt,
    output wire [31:0] debug_sector_cnt
);
    localparam signed [ANG_WIDTH-1:0] SCP_LO = 8'sd0;
    localparam signed [ANG_WIDTH-1:0] SCP_HI = 8'sd64;

    wire in_scp = ($signed(total_phase) >= SCP_LO) &&
                  ($signed(total_phase) <  SCP_HI);

    reg [31:0] sector_cnt, total_cnt;

    always @(posedge clk) begin
        if (rst) begin
            total_cnt        <= 32'd0;
            sector_cnt       <= 32'd0;
            detection_done   <= 1'b0;
            detection_result <= 1'b0;
        end else if (!detection_done) begin
            if (en && total_valid) begin
                total_cnt <= total_cnt + 32'd1;
                if (in_scp)
                    sector_cnt <= sector_cnt + 32'd1;
            end
           
            if ((en && total_valid) ? (total_cnt + 1 == N_SS[31:0])
                                    : (total_cnt     == N_SS[31:0])) begin
                detection_done   <= 1'b1;
                detection_result <= ((sector_cnt + (en && total_valid && in_scp ? 1 : 0))
                                      > ETA_HP[31:0]) ? 1'b1 : 1'b0;
            end
        end
    end

    assign debug_total_cnt  = total_cnt;
    assign debug_sector_cnt = sector_cnt;
endmodule

