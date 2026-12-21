%% ========================================================================
% FAST SS-ADCFD vs ADCFD SIMULATION
%
% Optimized Version:
% 1. Fast manual OFDM generation
% 2. Manual AWGN
% 3. No binoinv() dependency
% 4. Fast Gaussian threshold approximation
% 5. Vectorized operations
%
% Smooth curves with fast execution
%% ========================================================================
clear;
clc;
close all;
Pfa_target = 0.05;
num_trials = 300;
SNRs = -25:1:20;
Nd = 8192;
Ncp = 1024;
% Nd = 8192;
% Ncp = 1024;
Nsym = Nd + Ncp;
nOFDMSyms = 8;
Nobs_adcfd = nOFDMSyms*Nsym - Nd;
Nobs_ss = nOFDMSyms*2 * Ncp;
p = 1/4;
z = 1.645; % For Pfa = 0.05
eta_adcfd = ceil( ...
    Nobs_adcfd*p + ...
    z*sqrt(Nobs_adcfd*p*(1-p)));
eta_ss = ceil( ...
    Nobs_ss*p + ...
    z*sqrt(Nobs_ss*p*(1-p)));
Pd_ssadcfd = zeros(size(SNRs));
Pd_adcfd = zeros(size(SNRs));
fprintf('Generating OFDM signal...\n');
tx = generate_ofdm_signal_fast( ...
    Nd, ...
    Ncp, ...
    nOFDMSyms);
signal_power = mean(abs(tx).^2);
fprintf('Signal generated.\n\n');
fprintf('====================================================\n');
fprintf('FAST Monte-Carlo Simulation Started\n');
fprintf('Trials per SNR = %d\n', num_trials);
fprintf('====================================================\n\n');
for i = 1:length(SNRs)
    snr_db = SNRs(i);
    fprintf('SNR = %3d dB\n', snr_db);
    detections_ss = 0;
    detections_ad = 0;
   
    noise_power = signal_power / (10^(snr_db/10));
    for t = 1:num_trials
     
        noise = sqrt(noise_power/2) * ...
            (randn(size(tx)) + 1j*randn(size(tx)));
        rx = tx + noise;
        detect_ss = ss_adcfd_detector_fast( ...
            rx, Nd, Ncp, eta_ss);
        detections_ss = detections_ss + detect_ss;
        detect_ad = adcfd_detector_fast( ...
            rx, Nd, eta_adcfd);
        detections_ad = detections_ad + detect_ad;
    end
    Pd_ssadcfd(i) = detections_ss / num_trials;
    Pd_adcfd(i) = detections_ad / num_trials;
    fprintf(' SS-ADCFD Pd = %.4f\n', Pd_ssadcfd(i));
    fprintf(' ADCFD Pd = %.4f\n\n', Pd_adcfd(i));
end
figure('Color','white');
plot(SNRs, Pd_ssadcfd, ...
    'b-o', ...
    'LineWidth',2.5, ...
    'MarkerSize',7, ...
    'MarkerFaceColor','b');
hold on;
plot(SNRs, Pd_adcfd, ...
    'r-s', ...
    'LineWidth',2.5, ...
    'MarkerSize',7, ...
    'MarkerFaceColor','r');
grid on;
xlabel('SNR (dB)', ...
    'FontSize',13, ...
    'FontWeight','bold');
ylabel('Probability of Detection (P_d)', ...
    'FontSize',13, ...
    'FontWeight','bold');
title('SS-ADCFD vs ADCFD', ...
    'FontSize',14, ...
    'FontWeight','bold');
legend( ...
    'SS-ADCFD', ...
    'ADCFD', ...
    'Location','southeast');
ylim([0 1.02]);
xlim([min(SNRs) max(SNRs)]);
yline(0.9,'--k','P_d = 0.9');
set(gca,'FontSize',12);
print('FAST_SSADCFD_vs_ADCFD.png', ...
    '-dpng', ...
    '-r720');
fprintf('====================================================\n');
fprintf('Simulation Completed Successfully.\n');
fprintf('====================================================\n');
function signal = generate_ofdm_signal_fast( ...
    Nd, ...
    Ncp, ...
    nOFDMSyms)
    nDataSC = floor(0.8 * Nd);
    signal = [];
    for k = 1:nOFDMSyms
        bitsI = randi([0 1], nDataSC, 1);
        bitsQ = randi([0 1], nDataSC, 1);
        qpsk = (2*bitsI-1) + 1j*(2*bitsQ-1);
        qpsk = qpsk ./ sqrt(2);
        X = zeros(Nd,1);
        start_idx = floor((Nd-nDataSC)/2) + 1;
        X(start_idx:start_idx+nDataSC-1) = qpsk;
        x = ifft(ifftshift(X));
        x_cp = [x(end-Ncp+1:end); x];
        signal = [signal; x_cp];
    end
    signal = signal ./ rms(signal);
end
function detection = ss_adcfd_detector_fast( ...
    x, Nd, Ncp, eta_HP)
    N = length(x);
    Nsym = Nd + Ncp;
    x_ss = zeros(size(x));
    num_symbols = floor(N/Nsym);
    for s = 0:num_symbols-1
        start_idx = s*Nsym + 1;
        x_ss(start_idx:start_idx+Ncp-1) = ...
            x(start_idx:start_idx+Ncp-1);
        tail_start = start_idx + Nd;
        tail_end = tail_start + Ncp - 1;
        x_ss(tail_start:tail_end) = ...
            x(tail_start:tail_end);
    end
    phi_x = angle(x_ss);
    phi_delay = zeros(N,1);
    phi_delay(Nd+1:end) = phi_x(1:end-Nd);
    Phi = wrapToPi(phi_x - phi_delay);
    valid = abs(x_ss) > 1e-10;
    Phi = Phi(valid);
    counter_S1 = sum( ...
        Phi >= -pi/4 & ...
        Phi < pi/4);
    detection = counter_S1 > eta_HP;
end
function detection = adcfd_detector_fast( ...
    x, Nd, eta_HP)
    N = length(x);
    phi_x = angle(x);
    phi_delay = zeros(N,1);
    phi_delay(Nd+1:end) = phi_x(1:end-Nd);
    Phi = wrapToPi(phi_x - phi_delay);
    Phi = Phi(Nd+1:end);
    counter_S1 = sum( ...
        Phi >= -pi/4 & ...
        Phi < pi/4);
    detection = counter_S1 > eta_HP;
end