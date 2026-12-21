`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07.05.2026 21:55:52
// Design Name: 
// Module Name: top_adcfd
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
module top_adcfd #(
    parameter N_CP       = 1024,
    parameter N_D        = 8192,
    // Removed N_TOTAL as it's not directly used within this module's logic
    parameter N_SYM      = N_CP + N_D,
    parameter N_SS       = N_CP * 4, // Fixed N_SS derivation
    parameter ETA_HP     = 1093,
    parameter ANG_WIDTH  = 8,
    parameter CORDIC_STG = 8
)(
    input  wire clk,
    input  wire rst, // This 'rst' is now the *synchronized* reset (s_rst_in) from fpga_top
    input  wire en,  // This 'en' is now the *synchronized* enable (s_en_in) from fpga_top
    input  wire signed [9:0] real_in,
    input  wire signed [9:0] imag_in,
    input  wire sample_valid,
    output wire detection_result,
    output wire detection_done,
    output wire [31:0] debug_total_cnt,
    output wire [31:0] debug_sector_cnt
);
    // Removed the internal rst synchronizer. The 'rst' input is now considered
    // to be the global synchronized reset.
    // All internal modules will now use this 'rst' instead of a local 'rst_sync'.

    wire signed [9:0] ss_real, ss_imag;
    wire cp_valid, first_cp, last_cp, sym_start;

    selective_sampler #(.N_CP(N_CP), .N_D(N_D)) u_sampler (
        .clk       (clk),
        .rst       (rst),           // Uses the synchronized 'rst'
        .real_in   (real_in),
        .imag_in   (imag_in),
        .data_valid(sample_valid),
        .real_out  (ss_real),
        .imag_out  (ss_imag),
        .cp_valid  (cp_valid),
        .first_cp  (first_cp),
        .last_cp   (last_cp),
        .sym_start (sym_start)
    );

    reg signed [9:0] ss_real_r, ss_imag_r;
    reg cp_valid_r, first_cp_r, last_cp_r;

    always @(posedge clk) begin
        if (rst) begin // Uses the synchronized 'rst'
            ss_real_r  <= 0; ss_imag_r  <= 0;
            cp_valid_r <= 0; first_cp_r <= 0; last_cp_r <= 0;
        end else begin
            ss_real_r  <= ss_real;  ss_imag_r  <= ss_imag;
            cp_valid_r <= cp_valid; first_cp_r <= first_cp;
            last_cp_r  <= last_cp;
        end
    end

    localparam CORDIC_PIPE = CORDIC_STG + 2;

    wire signed [ANG_WIDTH-1:0] phi_x;
    wire                        cordic_valid;

    reg [CORDIC_PIPE-1:0] first_cp_pipe, last_cp_pipe;

    cordic_arctan_pipe u_cordic (
        .clk       (clk),
        .reset     (rst), // Uses the synchronized 'rst'
        .valid_in  (cp_valid_r),
        .real_in   (ss_real_r),
        .imag_in   (ss_imag_r),
        .arctan_out(phi_x),
        .valid_out (cordic_valid)
    );

    always @(posedge clk) begin
        if (rst) begin // Uses the synchronized 'rst'
            first_cp_pipe <= 0;
            last_cp_pipe  <= 0;
        end else begin
            first_cp_pipe <= {first_cp_pipe[CORDIC_PIPE-2:0], first_cp_r};
            last_cp_pipe  <= {last_cp_pipe [CORDIC_PIPE-2:0], last_cp_r};
        end
    end

    wire first_cp_out = first_cp_pipe[CORDIC_PIPE-1];
    wire last_cp_out  = last_cp_pipe [CORDIC_PIPE-1];

    reg signed [ANG_WIDTH-1:0] phi_x_r;
    reg cordic_valid_r, first_cp_out_r, last_cp_out_r;

    always @(posedge clk) begin
        if (rst) begin // Uses the synchronized 'rst'
            phi_x_r        <= 0; cordic_valid_r  <= 0;
            first_cp_out_r <= 0; last_cp_out_r   <= 0;
        end else begin
            phi_x_r        <= phi_x;
            cordic_valid_r <= cordic_valid;
            first_cp_out_r <= first_cp_out;
            last_cp_out_r  <= last_cp_out;
        end
    end

    wire signed [ANG_WIDTH-1:0] phi_x_delayed;
    wire delayed_valid;

    phase_delay #(
        .N_D      (N_D),
        .ANG_WIDTH(ANG_WIDTH)
    ) u_delay (
        .clk           (clk),
        .rst           (rst), // Uses the synchronized 'rst'
        .angle_in      (phi_x_r),
        .angle_in_valid(cordic_valid_r && first_cp_out_r),
        .valid_in      (cordic_valid_r && first_cp_out_r),
        .angle_out     (phi_x_delayed),
        .valid_out     (delayed_valid)
    );

    wire signed [ANG_WIDTH-1:0] phi_alpha_raw;
    reg  signed [ANG_WIDTH-1:0] phi_alpha_pipe [0:CORDIC_PIPE];
    integer i;

    phi_alpha_integrator #(
        .FRAC_BITS    (16),
        .ANG_WIDTH    (ANG_WIDTH),
        .PRECOMP_STEP (32'd209715)
    ) u_alpha (
        .clk          (clk),
        .rst          (rst), // Uses the synchronized 'rst'
        .en           (sample_valid),
        .update_en    (1'b1),
        .N_sym        (16'd0),
        .phi_alpha_out(phi_alpha_raw)
    );

    always @(posedge clk) begin
        if (rst) begin // Uses the synchronized 'rst'
            for (i = 0; i <= CORDIC_PIPE; i = i + 1)
                phi_alpha_pipe[i] <= 0;
        end else begin
            phi_alpha_pipe[0] <= phi_alpha_raw;
            for (i = 0; i < CORDIC_PIPE; i = i + 1)
                phi_alpha_pipe[i+1] <= phi_alpha_pipe[i];
        end
    end

    wire signed [ANG_WIDTH-1:0] phi_alpha = phi_alpha_pipe[CORDIC_PIPE];

    wire signed [ANG_WIDTH-1:0] total_phase;
    wire total_valid;

    total_phase_compute #(.ANG_WIDTH(ANG_WIDTH)) u_phase (
        .clk          (clk),
        .rst          (rst), // Uses the synchronized 'rst'
        .valid_in     (cordic_valid_r && last_cp_out_r && delayed_valid),
        .phi_x_curr   (phi_x_r),
        .phi_x_delayed(phi_x_delayed),
        .phi_alpha    (phi_alpha),
        .total_phase  (total_phase),
        .valid_out    (total_valid)
    );

    uniform_test #(
        .N_SS     (N_SS),
        .ETA_HP   (ETA_HP),
        .ANG_WIDTH(ANG_WIDTH)
    ) u_uniform_test (
        .clk             (clk),
        .rst             (rst), // Uses the synchronized 'rst'
        .en              (en),  // Uses the synchronized 'en'
        .total_phase     (total_phase),
        .total_valid     (total_valid),
        .detection_result(detection_result),
        .detection_done  (detection_done),
        .debug_total_cnt (debug_total_cnt),
        .debug_sector_cnt(debug_sector_cnt)
    );

endmodule

