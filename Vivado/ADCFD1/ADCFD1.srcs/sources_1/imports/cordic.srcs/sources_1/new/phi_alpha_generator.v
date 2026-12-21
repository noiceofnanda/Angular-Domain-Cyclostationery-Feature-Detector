`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 08.03.2026 16:34:48
// Design Name: 
// Module Name: phi_alpha_generator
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

module phi_alpha_integrator #(
    parameter FRAC_BITS  = 16,
    parameter ANG_WIDTH  = 8,
    parameter [31:0] PRECOMP_STEP = 32'd209715
)(
    input  wire                        clk, rst, en, update_en,
    input  wire [15:0]                 N_sym,
    output reg  signed [ANG_WIDTH-1:0] phi_alpha_out
);
    localparam signed [31:0] WRAP_POS =  32'sd8388608;
    localparam signed [31:0] WRAP_NEG = -32'sd8388608;
    localparam signed [31:0] WRAP_2PI =  32'sd16777216;

    reg  signed [31:0] accumulator;
    wire signed [31:0] acc_next    = accumulator + $signed({1'b0, PRECOMP_STEP});
    wire signed [31:0] acc_wrapped = (acc_next >= WRAP_POS) ? (acc_next - WRAP_2PI) :
                                     (acc_next <  WRAP_NEG) ? (acc_next + WRAP_2PI) :
                                      acc_next;

    always @(posedge clk) begin
        if (rst) begin
            accumulator   <= 32'sd0;
            phi_alpha_out <= {ANG_WIDTH{1'b0}};
        end else if (en && update_en) begin
            accumulator   <= acc_wrapped;
            phi_alpha_out <= acc_wrapped[ANG_WIDTH+FRAC_BITS-1:FRAC_BITS];
        end
    end
endmodule

module total_phase_compute #(parameter ANG_WIDTH = 8)(
    input  wire                        clk, rst, valid_in,
    input  wire signed [ANG_WIDTH-1:0] phi_x_curr, phi_x_delayed, phi_alpha,
    output reg  signed [ANG_WIDTH-1:0] total_phase,
    output reg                         valid_out
);
    wire signed [ANG_WIDTH:0] diff_step1, total_wide, wrapped;

    assign diff_step1 = {phi_x_curr[ANG_WIDTH-1],   phi_x_curr}
                      - {phi_x_delayed[ANG_WIDTH-1], phi_x_delayed};
    assign total_wide = diff_step1 - {phi_alpha[ANG_WIDTH-1], phi_alpha};

    assign wrapped = (total_wide >  9'sd127) ? (total_wide - 9'sd256) :
                     (total_wide < -9'sd128) ? (total_wide + 9'sd256) :
                      total_wide;

    always @(posedge clk) begin
        if (rst) begin
            total_phase <= 0; valid_out <= 0;
        end else begin
            valid_out   <= valid_in;
            total_phase <= valid_in ? wrapped[ANG_WIDTH-1:0] : total_phase;
        end
    end
endmodule