%[text] # LQR on the pitch model: let the cost function place the poles
%[text] In Lecture 6 four closed-loop poles were chosen by hand and `place` found the gains that put them there. Four judgement calls, and nothing to say whether they were the right four.
%[text] This script asks the question the other way round: say what you care about, and let the maths return the gains.
clear; close all

%[text] ## The aircraft
%[text] Longitudinal dynamics of a transport aircraft, trimmed straight and level at 30,000 ft and 200 m/s. States are $\alpha$ (rad), $V$ (m/s), $q$ (rad/s) and $\theta$ (rad); the input is elevator in **degrees**, and `C` converts the angular states to degrees on the way out.
A = [-0.588000941886060, -0.000484935754092,  0.963643453059232, -0.000000000454322;
      6.459513856016452, -0.011443543059519, -0.109334336557893, -9.809999999798579;
     -4.067893565843600,  0.000000001403541, -0.861233113428480,  0;
      0,                  0,                  1,                  0];
B = [-0.001137787162932; 0.006666830504821; -0.125820313677222; 0];
r2d = 180/pi;
C = diag([r2d, 1, r2d, r2d]);
D = zeros(4, 1);

p_ol = eig(A);
fprintf('Open loop:\n');
for k = 1:2:4
    wn_k = abs(p_ol(k)); z_k = -real(p_ol(k))/wn_k;
    fprintf('  %7.4f +- %6.4fj   wn %.3f rad/s, zeta %.3f\n', ...
            real(p_ol(k)), abs(imag(p_ol(k))), wn_k, z_k);
end
fprintf('  the fast pair is the short period, the slow one the phugoid\n');

%[text] ## Lecture 6, by hand
%[text] The poles were put at $-3 \pm 2j$ for the short period and on the real axis at $-0.1$ and $-0.2$ for the phugoid. `place` returns gains on the **states**; dividing by `C` turns them into gains on the measurements, in degrees.
p_want = [-3+2i, -3-2i, -0.1, -0.2];
Kx_place = place(A, B, p_want);
Ky_place = Kx_place / C;
fprintf('\nPlaced gains, per degree: [%.3f %.3f %.3f %.3f]\n', Ky_place);
fprintf('check: closed-loop poles are %s\n', mat2str(round(eig(A - B*Kx_place), 4)));

%[text] **Mind the sign.** `place` returns $\mathbf{K}$ for the law $u = -\mathbf{Kx}$, so the control law that puts those poles there is
fprintf('  deltae = %+.3f*alpha %+.3f*V %+.3f*q %+.3f*theta   (degrees)\n', -Ky_place);
%[text] which is $-\mathbf{K}$ written out, not $\mathbf{K}$. Flip it and the aircraft is unstable, so it is worth the ten seconds of checking.

%[text] ## The same job, stated as a cost
%[text] Rather than four pole locations, say what a unit of each state costs you and what a unit of elevator costs you:
%[text] $$ J = \int_0^\infty \left( \mathbf{x}^T\mathbf{Q}\mathbf{x} + \mathbf{u}^T\mathbf{R}\mathbf{u} \right) dt $$
%[text] **Bryson's rule** gives a first guess with the units handled: weight each term by one over the square of the largest value you are happy to see.
a_max = deg2rad(10);    % alpha
V_max = 5;              % m/s
q_max = deg2rad(20);    % pitch rate
th_max = deg2rad(10);   % theta
u_max = 5;              % elevator, degrees

Q = diag([1/a_max^2, 1/V_max^2, 1/q_max^2, 1/th_max^2]);
Rw = 1.0 %[control:slider:Rw]{"position":[6,9],"min":0.1,"max":20,"step":0.1}
R = Rw / u_max^2;

Kx_lqr = lqr(A, B, Q, R);
Ky_lqr = Kx_lqr / C;
fprintf('\nLQR gains,    per degree: [%.3f %.3f %.3f %.3f]\n', Ky_lqr);
fprintf('LQR poles: %s\n', mat2str(round(eig(A - B*Kx_lqr), 3)));
fprintf('placed    : %s\n', mat2str(round(eig(A - B*Kx_place), 3)));

%[text] **Drag `Rw`.** Large R means elevator is expensive and the poles creep back towards the open-loop ones; small R buys speed with control effort.

%[text] ## What each one costs in elevator
%[text] $u = -\mathbf{Kx}$ is a **regulator**: it drives the states to zero. So ask it the question it was built for. Start the aircraft one degree nose-up and let each design put it back.
Cth = [0 0 0 r2d];                                  % theta, in degrees
plantK = @(Kx) ss(A - B*Kx, B, [Cth; -Kx], [0; 1]); % outputs: theta (deg), elevator (deg)

x0 = [0; 0; 0; deg2rad(1)];                         % one degree of theta, nothing else
t  = 0:0.02:60;
y_place = initial(plantK(Kx_place), x0, t);
y_lqr   = initial(plantK(Kx_lqr),   x0, t);

figure
subplot(2,1,1)
plot(t, y_place(:,1), 'LineWidth', 1.5); hold on
plot(t, y_lqr(:,1), 'LineWidth', 1.5); grid on; yline(0, 'k')
ylabel('\theta (deg)'); legend('placed by hand', 'LQR', 'Location', 'northeast')
title('One degree of pitch, put back')
subplot(2,1,2)
plot(t, y_place(:,2), 'LineWidth', 1.5); hold on
plot(t, y_lqr(:,2), 'LineWidth', 1.5); grid on
ylabel('\delta_e (deg)'); xlabel('time (s)')
title('What it asks of the elevator')

settle = @(y) t(min(find(abs(y) > 0.02*max(abs(y)), 1, 'last') + 1, numel(t)));
fprintf('\n                 peak elevator (deg)   theta back inside 2%% (s)\n');
fprintf('placed by hand   %17.3f   %22.1f\n', max(abs(y_place(:,2))), settle(y_place(:,1)));
fprintf('LQR              %17.3f   %22.1f\n', max(abs(y_lqr(:,2))), settle(y_lqr(:,1)));

%[text] **That is the trade, in two numbers.** Drag `Rw` up and the elevator trace shrinks while the settling stretches; drag it down and the opposite. You are not choosing poles, you are choosing a price.

%[text] ## Tracking needs something the regulator does not have
%[text] A regulator returns the states to zero, so a demand has to be built in. One way is to scale the reference by a number computed from the model; another is to add an integrator and let `lqi` weight it with everything else. The second does not care that the model is wrong, which is this morning's lesson arriving a second time.
plant_i = ss(A, B, Cth, 0);                  % output theta, in degrees
Q_i = blkdiag(Q, 1);                         % one weight more: the integral of the error
K_i = lqi(plant_i, Q_i, R);
fprintf('\nlqi gains (states, then integrator): %s\n', mat2str(round(K_i, 3)));

%[text] `lqi` returns $\mathbf{K} = [\mathbf{K}_x \; K_i]$ for $u = -\mathbf{K}_x\mathbf{x} - K_i x_i$, with $\dot{x_i} = r - y$. Build that loop by hand once, so the signs are yours rather than a black box's:
Ai = [A - B*K_i(1:4), -B*K_i(5); -Cth, 0];
Bi = [zeros(4,1); 1];
cl_i = ss(Ai, Bi, [Cth, 0], 0);

t2 = 0:0.02:40;
y_i = lsim(cl_i, ones(size(t2)), t2);

figure
plot(t2, y_i, 'LineWidth', 1.5); grid on; yline(1, 'k--')
xlabel('time (s)'); ylabel('\theta (deg)')
title('One degree demanded, with the integrator in the loop')
si = stepinfo(y_i, t2, 1);
fprintf('lqi tracking: rise %.2f s, settling %.1f s, overshoot %.1f%%, steady state %.4f deg\n', ...
        si.RiseTime, si.SettlingTime, si.Overshoot, y_i(end));

%[text] ## Worth noticing
%[text] Lecture 6's cascaded design, inner loop placed by hand and an outer PI tuned on a root locus, reported a rise time of **0.41 s**, settling of **2.74 s** and **6.7%** overshoot. The loop above gets there from one line of weights and one call to `lqi`.
%[text] That is not an argument that LQR is better. It is an argument about where the judgement goes: into four pole locations and a zero, or into what a degree of error and a degree of elevator are worth to you.
%[text] **Try it.** Put a 20% error into the model the controller was designed against, rebuild the loop with the gains you already have, and see which part of the answer moves.
