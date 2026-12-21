`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 08.03.2026 16:30:58
// Design Name: 
// Module Name: delay_ram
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

module phase_delay #(
    parameter N_D        = 64,
    parameter ANG_WIDTH  = 8,
    parameter ADDR_WIDTH = $clog2(N_D)
)(
    input  wire                        clk,
    input  wire                        rst,
    input  wire signed [ANG_WIDTH-1:0] angle_in,
    input  wire                        angle_in_valid,
    input  wire                        valid_in,
    output wire signed [ANG_WIDTH-1:0] angle_out,
    output wire                        valid_out
);
    (* ram_style = "distributed" *) reg signed [ANG_WIDTH-1:0] mem       [0:N_D-1];
    (* ram_style = "distributed" *) reg                        valid_mem [0:N_D-1];
    reg [ADDR_WIDTH-1:0] wr_ptr;

    integer k;
    initial begin
        for (k = 0; k < N_D; k = k + 1) begin
            mem[k] = {ANG_WIDTH{1'b0}}; valid_mem[k] = 1'b0;
        end
    end

    assign angle_out = mem[wr_ptr];
    assign valid_out = valid_mem[wr_ptr];

    always @(posedge clk) begin
        if (rst) begin
            wr_ptr <= 0;
        end else begin
            mem[wr_ptr]       <= angle_in_valid ? angle_in : {ANG_WIDTH{1'b0}};
            valid_mem[wr_ptr] <= valid_in;
            wr_ptr <= (wr_ptr == N_D-1) ? 0 : wr_ptr + 1;
        end
    end
endmodule
