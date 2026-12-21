`timescale 1ns / 1ps

module tb_top_adcfd;


    parameter TOTAL_SAMPLES = 25600;  
    reg clk;
    reg rst;
    reg en;
    reg signed [9:0] real_in;
    reg signed [9:0] imag_in;
    reg sample_valid;

    wire detection_result;
    wire detection_done;

    top_adcfd #(
        .N_CP   (16),
        .N_D    (64),
        .N_SS   (5120),
        .ETA_HP (1375)
    ) dut (
        .clk(clk),
        .rst(rst),
        .en(en),
        .real_in(real_in),
        .imag_in(imag_in),
        .sample_valid(sample_valid),
        .detection_result(detection_result),
        .detection_done(detection_done)
    );

    always #5 clk = ~clk;

    reg signed [19:0] ofdm_mem   [0:TOTAL_SAMPLES-1];
    reg signed [19:0] noise_mem  [0:TOTAL_SAMPLES-1];

    integer i;

    task run_test;
        input integer mode; // 0 = OFDM, 1 = Noise
        begin
            $display("\n===============================");
            if (mode == 0)
                $display("Running OFDM Test");
            else
                $display("Running Noise Test");
            $display("===============================");

            sample_valid = 0;
            #40;
            rst = 0;
            en  = 1;

            // Feed samples
            for (i = 0; i < TOTAL_SAMPLES; i = i + 1) begin
                @(posedge clk);

                sample_valid <= 1;

                if (mode == 0) begin
                    real_in <= ofdm_mem[i][19:10];
                    imag_in <= ofdm_mem[i][9:0];
                end else begin
                    real_in <= noise_mem[i][19:10];
                    imag_in <= noise_mem[i][9:0];
                end
            end

            // Stop input
            @(posedge clk);
            sample_valid <= 0;

            // Wait for detection
            wait(detection_done);

            $display("Detection Done!");
            $display("Result = %d (1=OFDM, 0=Noise)", detection_result);

        end
    endtask

    initial begin
        clk = 0;
        rst = 1;
        en  = 0;
        sample_valid = 0;
        real_in = 0;
        imag_in = 0;

        $readmemh("ofdm_out.mem", ofdm_mem);
        #10;

        $readmemh("noise_test.mem", noise_mem);

        #100;
        run_test(0);
        rst = 1;
        #10;
        rst = 0;
        run_test(1);

        $display("\nSimulation Finished.");
        $stop;
    end

endmodule