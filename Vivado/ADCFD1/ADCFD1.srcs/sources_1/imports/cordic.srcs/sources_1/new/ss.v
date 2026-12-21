`timescale 1ns / 1ps

module selective_sampler #(
    parameter N_CP      = 16,
    parameter N_D       = 64,
    parameter N_SYM     = N_CP + N_D,
    parameter CNT_WIDTH = $clog2(N_SYM)
)(
    input  wire                clk,
    input  wire                rst,
    input  wire signed [9:0]   real_in,
    input  wire signed [9:0]   imag_in,
    input  wire                data_valid,
    output reg  signed [9:0]   real_out,
    output reg  signed [9:0]   imag_out,
    output reg                 cp_valid,
    output reg                 first_cp,
    output reg                 last_cp,
    output reg                 sym_start
);
    reg [CNT_WIDTH-1:0] sym_cnt;
    reg first_cp_n, last_cp_n;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            sym_cnt  <= 0; cp_valid <= 0; first_cp <= 0;
            last_cp  <= 0; sym_start <= 0;
            real_out <= 0; imag_out  <= 0;
        end else if (data_valid) begin
            first_cp_n = (sym_cnt < N_CP[CNT_WIDTH-1:0]);
            last_cp_n  = (sym_cnt >= N_SYM - N_CP);
            sym_start  <= (sym_cnt == 0);
            first_cp   <= first_cp_n;
            last_cp    <= last_cp_n;
            cp_valid   <= first_cp_n | last_cp_n;
            if (first_cp_n | last_cp_n) begin
                real_out <= real_in; imag_out <= imag_in;
            end else begin
                real_out <= 0; imag_out <= 0;
            end
            if (sym_cnt == N_SYM - 1) sym_cnt <= 0;
            else                       sym_cnt <= sym_cnt + 1;
        end else begin
            sym_start <= 0; cp_valid <= 0; first_cp <= 0; last_cp <= 0;
        end
    end
endmodule
