`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 12.03.2026 23:25:39
// Design Name: 
// Module Name: tb_top_adcfd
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
`timescale 1ns / 1ps

module tb_top_adcfd;

    localparam CLK_PERIOD    = 10.0;
    localparam ND            = 16;
    localparam NCP           = 4;
    localparam NSYM          = ND + NCP; // 20
    localparam NUM_SYMBOLS   = 5;
    localparam TOTAL_SAMPLES = NUM_SYMBOLS * NSYM; // 100

    reg         clk             = 0;
    reg         reset           = 1;
    reg         en              = 0;
    reg signed [9:0] real_in    = 0;
    reg signed [9:0] imag_in    = 0;
    reg         sample_valid    = 0;

    wire [31:0] sector_counter;
    wire        detection_result;
    wire        detection_done;

    wire [31:0] debug_total_cp_samples;
    wire [15:0] debug_symbol_position;
    wire [7:0]  debug_phi_x;
    wire [7:0]  debug_total_phase;
    wire        cordic_done_debug;
    wire        debug_processing_complete;
    wire        debug_cp_sample_en;

    integer     i;
    integer     pass_count = 0;
    integer     fail_count = 0;

    always #(CLK_PERIOD/2) clk = ~clk;

    top_adcfd u_top (
        .clk                    (clk),
        .rst                  (reset),
        .en                     (en),
        .real_in                (real_in),
        .imag_in                (imag_in),
        .sample_valid           (sample_valid),
        .detection_result       (detection_result),
        .detection_done         (detection_done)
    );


    task do_reset;
        begin
            reset = 1; en = 0; sample_valid = 0;
            # (30 * CLK_PERIOD);
            reset = 0;
            # (10 * CLK_PERIOD);
        end
    endtask

    task test_noise_only;
        input integer test_num;
        begin
            $display("\n=== TEST %0d : NOISE ONLY (expect 0) ===", test_num);
            do_reset();
            en = 1;

            for (i = 0; i < TOTAL_SAMPLES; i = i + 1) begin
                @(posedge clk);
                sample_valid = 1;
                real_in = $signed($random) % 200 - 100;
                imag_in = $signed($random) % 200 - 100;
            end

            @(posedge clk); sample_valid = 0;
            wait(detection_done);
            #50;

            $display("NOISE → sector=%4d  total_cp=%3d  detect=%b",
                     sector_counter, debug_total_cp_samples, detection_result);

            if (detection_result) begin
                pass_count = pass_count + 1;
            end else begin
                fail_count = fail_count + 1;
            end
            en = 0; #100;
        end
    endtask

    task test_signal_present;
        input integer test_num;
        begin
            $display("\n=== TEST %0d : SIGNAL PRESENT (expect 1) ===", test_num);
            do_reset();
            en = 1;

            for (i = 0; i < TOTAL_SAMPLES; i = i + 1) begin
                @(posedge clk);
                sample_valid = 1;

                if (i % NSYM < NCP) begin
                    // Strong negative angle bias
                    real_in = 110 + ($signed($random)%20 - 10);
                    imag_in = -95  + ($signed($random)%20 - 10);
                end else begin
                    real_in = $signed($random) % 180 - 90;
                    imag_in = $signed($random) % 180 - 90;
                end
            end

            @(posedge clk); sample_valid = 0;
            wait(detection_done);
            #50;

            $display("SIGNAL → sector=%4d  total_cp=%3d  detect=%b",
                     sector_counter, debug_total_cp_samples, detection_result);

            if (detection_result) begin
                pass_count = pass_count + 1;
            end else begin
                fail_count = fail_count + 1;
            end
            en = 0; #100;
        end
    endtask

    initial begin
        $display("======================================");
        $display("     ADCFD Simulation Started");
        $display("======================================");

        do_reset();

        test_noise_only(1);
        test_signal_present(2);

        $display("\n======================================");
        $display("  SUMMARY   Passed: %0d   Failed: %0d", pass_count, fail_count);
        $display("======================================\n");

        #200;
        $finish;
    end

endmodule