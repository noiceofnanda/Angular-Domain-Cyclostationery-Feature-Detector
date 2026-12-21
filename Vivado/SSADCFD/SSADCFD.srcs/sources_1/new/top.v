`timescale 1ns / 1ps


module top_adcfd #(
    parameter N_CP       = 16,
    parameter N_D        = 64,
    parameter N_TOTAL    = 25600,
    parameter N_SYM      = N_CP + N_D,               
    parameter N_SS       = N_CP * (N_TOTAL / N_SYM),  
    parameter ETA_HP     = 1362,
    parameter ANG_WIDTH  = 8,
    parameter CORDIC_STG = 8
)(
    input  wire clk,
    input  wire rst,
    input  wire en,
    input  wire signed [9:0] real_in,
    input  wire signed [9:0] imag_in,
    input  wire sample_valid,
    output wire detection_result,
    output wire detection_done,
    output wire [31:0] debug_total_cnt,
    output wire [31:0] debug_sector_cnt
);

    (* ASYNC_REG = "TRUE" *) reg rst_sync_d1;
    (* ASYNC_REG = "TRUE" *) reg rst_sync_d2;
    wire rst_sync = rst_sync_d2;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            rst_sync_d1 <= 1'b1;
            rst_sync_d2 <= 1'b1;
        end else begin
            rst_sync_d1 <= 1'b0;
            rst_sync_d2 <= rst_sync_d1;
        end
    end

    wire signed [9:0] ss_real, ss_imag;
    wire cp_valid, first_cp, last_cp, sym_start;

    selective_sampler #(.N_CP(N_CP), .N_D(N_D)) u_sampler (
        .clk       (clk),
        .rst       (rst),           // raw async rst, not rst_sync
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
        if (rst_sync) begin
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
        .reset     (rst_sync),
        .valid_in  (cp_valid_r),
        .real_in   (ss_real_r),
        .imag_in   (ss_imag_r),
        .arctan_out(phi_x),
        .valid_out (cordic_valid)
    );

    always @(posedge clk) begin
        if (rst_sync) begin
            first_cp_pipe <= 0;
            last_cp_pipe  <= 0;
        end else begin
            // *** FIX: was {pipe[CORDIC_PIPE-1:0], sig} ***
            first_cp_pipe <= {first_cp_pipe[CORDIC_PIPE-2:0], first_cp_r};
            last_cp_pipe  <= {last_cp_pipe [CORDIC_PIPE-2:0], last_cp_r};
        end
    end


    wire first_cp_out = first_cp_pipe[CORDIC_PIPE-1];
    wire last_cp_out  = last_cp_pipe [CORDIC_PIPE-1];


    reg signed [ANG_WIDTH-1:0] phi_x_r;
    reg cordic_valid_r, first_cp_out_r, last_cp_out_r;

    always @(posedge clk) begin
        if (rst_sync) begin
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
        .rst           (rst_sync),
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
        .rst          (rst_sync),
        .en           (sample_valid),
        .update_en    (1'b1),
        .N_sym        (16'd0),
        .phi_alpha_out(phi_alpha_raw)
    );

    always @(posedge clk) begin
        if (rst_sync) begin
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
        .rst          (rst_sync),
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
        .rst             (rst_sync),
        .en              (en),
        .total_phase     (total_phase),
        .total_valid     (total_valid),
        .detection_result(detection_result),
        .detection_done  (detection_done),
        .debug_total_cnt (debug_total_cnt),
        .debug_sector_cnt(debug_sector_cnt)
    );

endmodule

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