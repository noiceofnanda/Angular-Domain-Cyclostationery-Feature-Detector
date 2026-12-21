# Angular-domain cyclostationary feature detector

This project compares ADCFD and SS-ADCFD for spectrum sensing. The MATLAB model generates OFDM signals and noise. Two Vivado projects implement the detectors in Verilog.

## Explore the design

- [Project report](Report/EndReport.pdf) covers the architecture and evaluation.
- [MATLAB model](Matlab/Matlab_Code.m) compares both detectors under simulated channel noise.
- [ADCFD1](Vivado/ADCFD1/ADCFD1.xpr) contains the CORDIC, delay RAM, phase generation and threshold logic.
- [SSADCFD](Vivado/SSADCFD/SSADCFD.xpr) includes the FPGA wrapper, Zybo Z7 constraints and simulation vectors.

## Run the simulation

Open either project in Vivado and check the simulation sources for `tb_top_adcfd.v`. For SSADCFD, make sure `ofdm_out.mem` and `noise_test.mem` are available in the simulator working directory. Both are under `SSADCFD.srcs/sim_1/imports/vivado_ofdm_data/`. Run behavioral simulation before regenerating synthesis and implementation outputs.

The report records the original measurements. The archived simulations have not been rerun for this release.
