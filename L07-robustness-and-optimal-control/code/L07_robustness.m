%[text] # Robustness: what moves the loop, and what you can say about it
%[text] The plant is the elevation rig as fitted, and the controller is a set of PID gains from the design logs. Everything below runs on those two.
%[text] Work down it. The sliders are the point of the first half: drag them and watch which one matters.
clear; close all
s = tf('s');

%[text] ## The rig, and a controller for it
K = 3.4; wn = 1.0; zeta = 0.06;              % the fitted plant
Kp = 0.119; Ki = 0.069; Kd = 0.105;          % the gains

G = K*wn^2 / (s^2 + 2*zeta*wn*s + wn^2);
C = Kp + Ki/s + Kd*s;
L = C*G;
S = feedback(1, L);      % sensitivity: reference to error
T = feedback(L, 1);      % complementary sensitivity: reference to output

[Gm, Pm, ~, Wcp] = margin(L);
fprintf('Nominal:  PM %.1f deg at %.2f rad/s,  peak |S| %.2f,  GM %.3g\n', ...
        Pm, Wcp, getPeakGain(S), Gm);

%[text] $S$ and $T$ are not independent. They sum to one at every frequency, which is the whole trade-off in one line:
fprintf('max |S + T - 1| over all frequency = %.2g\n', norm(S + T - 1, inf));

%%
%[text] ## Sweep a parameter and watch the loop move
%[text] **Drag one slider at a time.** `Kmul` scales the plant gain; `wmul` scales its natural frequency. Both run from 0.7 to 1.3, so each is a $\pm30\%$ error in the model you designed against.
%[text] Watch the phase margin and the peak of $|S|$, not just the step.
Kmul = 1.0 %[control:slider:Kmul]{"position":[8,11],"min":0.7,"max":1.3,"step":0.05}
wmul = 1.0 %[control:slider:wmul]{"position":[8,11],"min":0.7,"max":1.3,"step":0.05}

Ki_ = K*Kmul; wi_ = wn*wmul;
Gi = Ki_*wi_^2 / (s^2 + 2*zeta*wi_*s + wi_^2);
Li = C*Gi;
[~, Pmi, ~, Wci] = margin(Li);
Msi = getPeakGain(feedback(1, Li));
info = stepinfo(feedback(Li, 1));
fprintf('K x%.2f, wn x%.2f:  PM %5.1f deg at %.2f rad/s,  peak |S| %.2f,  overshoot %.1f%%\n', ...
        Kmul, wmul, Pmi, Wci, Msi, info.Overshoot);

figure
subplot(2,1,1)
step(feedback(L,1), 25, 'k--'); hold on; step(feedback(Li,1), 25); grid on
legend('nominal', 'swept', 'Location', 'southeast'); title('Closed loop')
subplot(2,1,2)
[mag, ph, w] = bode(Li, logspace(-2, 2, 500));
semilogx(w, squeeze(ph), 'LineWidth', 1.5); grid on; hold on
yline(-180, 'k'); plot(Wci, Pmi - 180, 'o', 'MarkerFaceColor', 'r')
ylabel('loop phase (deg)'); xlabel('frequency (rad/s)')
title('The gap from the dot up to -180 is the phase margin')

%[text] **Gain is the one that does not matter much.** Integral action holds $\lvert S(0)\rvert$ at zero whatever $K$ is, and crossover slides along a shallow slope.
%[text] **Natural frequency is the one that does.** It relocates the resonance instead of scaling it, and drags crossover with it.

%%
%[text] ## Where the trade-off lives
%[text] Tracking and disturbance rejection want $S$ small. Noise rejection wants $T$ small. They sum to one, so you are choosing **where**, not **whether**.
figure
bodemag(S, 'b', T, 'r', {1e-2, 1e2}); grid on
legend('S: disturbance and tracking', 'T: noise', 'Location', 'east')
title('You get to choose the crossover, not the identity')

%%
%[text] ## Disturbance or noise? Simulate them one at a time
%[text] A draught is a slow push at the **plant input**. Sensor hash is fast and arrives on the **measurement**. The giveaway is the control signal.
%[text] One honest detail first. An ideal derivative is not causal, so MATLAB will not simulate noise into the control signal through it. Give the D term the filter you would have to implement anyway, well above crossover, and the question becomes answerable.
Tf = 0.01;                                           % 100 rad/s, crossover is 1.2
Cf = Kp + Ki/s + Kd*s/(Tf*s + 1);

t = 0:0.01:40;
d = 0.3*(t > 10);                                    % a step disturbance
rng(1); n = 0.002*randn(size(t));                    % measurement noise

y_d = lsim(feedback(G, Cf), d, t);                   % disturbance to output
u_n = lsim(-feedback(Cf, G), n, t);                  % noise to control signal
y_n = lsim(feedback(Cf*G, 1), n, t);                 % noise to output

figure
subplot(2,1,1); plot(t, y_d); grid on
title('Output, with a step disturbance at the plant input at t = 10 s')
ylabel('elevation')
subplot(2,1,2); plot(t, u_n); grid on
title('Control signal, with measurement noise only')
ylabel('volts'); xlabel('time (s)')
rms_ = @(x) sqrt(mean(x.^2));
fprintf('Noise: the output moves %.4f rms, the control signal moves %.4f rms\n', rms_(y_n), rms_(u_n));

%[text] **Noise reaches the actuator before it reaches the output.** That is why you look at the control signal to find it.

%%
%[text] ## Margins, and when they lie
%[text] This loop never crosses $-180^\circ$, so the gain margin is infinite and MATLAB returns `NaN` for the frequency. That is not a bug, and it is not a licence to relax.
disp(allmargin(L))
fprintf('peak |S| = %.2f   <- quote this one\n', norm(S, inf));

%[text] A disk margin asks the same question with gain and phase varying together, which is closer to what a real plant does to you:
DM = diskmargin(L);
fprintf('disk margin: gain x%.2f to x%.2f, phase +-%.1f deg\n', ...
        DM.GainMargin(1), DM.GainMargin(2), DM.PhaseMargin(2));

%%
%[text] ## Bounding what you do not know
%[text] **With the Robust Control Toolbox**, the parameter is a range and the worst case over it is computed rather than sampled:
Ku = ureal('K', K, 'Percentage', 20);
wu = ureal('wn', wn, 'Percentage', 20);
Lu = Ku*wu^2*(Kd*s^2 + Kp*s + Ki) / (s*(s^2 + 2*zeta*wu*s + wu^2));
sm = robstab(feedback(Lu, 1));
wc = wcgain(feedback(1, Lu));
fprintf('robstab %.2f (it takes that many times the range to break it)\n', sm.LowerBound);
fprintf('worst-case peak |S| %.2f at %.2f rad/s\n', wc.UpperBound, wc.CriticalFrequency);

%[text] **Without it**, draw the parameters yourself and count what survives. Five lines, and it runs anywhere:
rng(0); N = 200; Pms = zeros(1, N); unstable = 0;
ws = warning('off', 'Control:analysis:MarginUnstable');   % we count them instead
for i = 1:N
    Ki_i = K*(1 + 0.2*randn);  wi_i = wn*(1 + 0.2*randn);
    Li_i = C * tf(Ki_i*wi_i^2, [1 2*zeta*wi_i wi_i^2]);
    [~, Pms(i)] = margin(Li_i);
    unstable = unstable + ~isstable(feedback(Li_i, 1));
end
warning(ws);
fprintf('%d of %d draws came out unstable\n', unstable, N);
sorted = sort(Pms);
fprintf('%.0f%% of 200 draws keep PM > 30 deg; median %.1f deg, 5th percentile %.1f deg\n', ...
        100*mean(Pms > 30), median(Pms), sorted(ceil(0.05*N)));

figure; histogram(Pms, 25); grid on
xlabel('phase margin (deg)'); ylabel('draws'); title('200 draws, 20% on K and \omega_n')
xline(30, 'r', 'LineWidth', 2);

%[text] **For a report, the distribution is often the more honest picture.** `robstab` gives you the exact worst case; the draws tell you how likely you are to be near it.
