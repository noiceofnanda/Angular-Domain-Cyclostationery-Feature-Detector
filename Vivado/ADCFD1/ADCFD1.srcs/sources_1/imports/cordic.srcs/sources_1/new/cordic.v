`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 20.02.2026 15:28:20
// Design Name: 
// Module Name: cordic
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

module cordic_arctan_pipe (
    input  wire        clk,
    input  wire        reset,
    input  wire        valid_in,
    input  wire signed [9:0]  real_in,
    input  wire signed [9:0]  imag_in,
    output reg  signed [7:0]  arctan_out,
    output reg                valid_out
);
    localparam XY_W   = 13;
    localparam Z_W    =  9;
    localparam STAGES =  8;

    wire signed [Z_W-1:0] lut [0:STAGES-1];
    assign lut[0] = 9'sd32; assign lut[1] = 9'sd19;
    assign lut[2] = 9'sd10; assign lut[3] = 9'sd5;
    assign lut[4] = 9'sd3;  assign lut[5] = 9'sd1;
    assign lut[6] = 9'sd1;  assign lut[7] = 9'sd0;

    reg signed [XY_W-1:0] px [0:STAGES];
    reg signed [XY_W-1:0] py [0:STAGES];
    reg signed [Z_W-1:0]  pz [0:STAGES];
    reg                   pv [0:STAGES];

    wire signed [XY_W-1:0] xin = {{XY_W-10{real_in[9]}}, real_in};
    wire signed [XY_W-1:0] yin = {{XY_W-10{imag_in[9]}}, imag_in};

    integer i;
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            for (i = 0; i <= STAGES; i = i+1) begin
                px[i] <= 0; py[i] <= 0; pz[i] <= 0; pv[i] <= 0;
            end
            arctan_out <= 0; valid_out <= 0;
        end else begin
            pv[0] <= valid_in;
            if (valid_in) begin
                if (real_in == 10'sd0) begin
                    px[0] <= 13'sd1; py[0] <= 13'sd0;
                    pz[0] <= (imag_in == 10'sd0) ? 9'sd0  :
                             (imag_in  > 10'sd0) ? 9'sd64 : -9'sd64;
                end else if (xin < 0) begin
                    px[0] <= -xin; py[0] <= -yin;
                    pz[0] <= (yin >= 0) ? 9'sd128 : -9'sd128;
                end else begin
                    px[0] <= xin; py[0] <= yin; pz[0] <= 9'sd0;
                end
            end else begin
                px[0] <= 0; py[0] <= 0; pz[0] <= 0;
            end

            begin : cordic_pipe_gen
                integer k;
                for (k = 1; k <= STAGES; k = k+1) begin
                    pv[k] <= pv[k-1];
                    if (pv[k-1]) begin
                        if (py[k-1] > 0) begin
                            px[k] <= px[k-1] + (py[k-1] >>> (k-1));
                            py[k] <= py[k-1] - (px[k-1] >>> (k-1));
                            pz[k] <= pz[k-1] + lut[k-1];
                        end else if (py[k-1] < 0) begin
                            px[k] <= px[k-1] - (py[k-1] >>> (k-1));
                            py[k] <= py[k-1] + (px[k-1] >>> (k-1));
                            pz[k] <= pz[k-1] - lut[k-1];
                        end else begin
                            px[k] <= px[k-1]; py[k] <= py[k-1]; pz[k] <= pz[k-1];
                        end
                    end else begin
                        px[k] <= 0; py[k] <= 0; pz[k] <= 0;
                    end
                end
            end

            valid_out <= pv[STAGES];
            if (pv[STAGES]) begin
                if      (pz[STAGES] >  9'sd127) arctan_out <=  8'sd127;
                else if (pz[STAGES] < -9'sd128) arctan_out <= -8'sd128;
                else                             arctan_out <= pz[STAGES][7:0];
            end else arctan_out <= 8'sd0;
        end
    end
endmodule
