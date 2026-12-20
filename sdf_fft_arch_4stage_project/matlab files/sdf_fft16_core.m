function y = sdf_fft16_core(x, dt) %#codegen
%SDF_FFT16_CORE  Radix-2 DIF Single-path Delay Feedback FFT, N = 16.
%
%   y = SDF_FFT16_CORE(x)      runs in double precision (default).
%   y = SDF_FFT16_CORE(x, dt)  runs with dt = 'double', 'single', or
%                               'fixed', using the per-signal type table
%                               from sdf_fft16_types.m.
%
%   Every stage is written out by hand (reg1/mult1 .. reg4) instead of
%   indexed through a cell array. Two reasons:
%     1) Coder can't compile regs{s} when s is a loop variable and the
%        cell's elements have different sizes (8,4,2,1) — a variable
%        index into a non-uniform cell array has no fixed memory layout.
%     2) It matches the FIR filter's own style: cast(x*b(k), 'like',
%        T.multK) written once per named signal, not through a cell.
%   Every cast now goes through cast(v, 'like', T.fieldName) — 'like'
%   pulls the class, complexity, and (for fixed) numerictype straight
%   from the template in sdf_fft16_types.m, so no dt switch/case is
%   needed at cast time. 'fixed' requires the Fixed-Point Designer
%   toolbox.

    if nargin < 2, dt = 'double'; end
    T = sdf_fft16_types(dt);

    N       = 16;
    LATENCY = 15;             % = N-1
    TOTAL   = N + LATENCY;

    cast_ = @(v, ty) cast(v, 'like', ty);

    % ---- pipeline state, one named register array per stage ----
    reg1 = repmat(cast_(complex(0), T.reg1), 1, 8);
    reg2 = repmat(cast_(complex(0), T.reg2), 1, 4);
    reg3 = repmat(cast_(complex(0), T.reg3), 1, 2);
    reg4 = repmat(cast_(complex(0), T.reg4), 1, 1);

    twCounter1 = 0;
    twCounter2 = 0;
    twCounter3 = 0;            % stage 4 has no twiddle

    % ---- final stage: memory + address logic (parallel output) ----
    % Samples drain out serially, in bit-reversed frequency order. This
    % stage writes each one straight into its bit-reversed (= natural)
    % address in a memory array, so the whole transform is available in
    % parallel, in natural order, once the array is full.
    mem      = repmat(cast_(complex(0), T.y), 1, N);
    outCount = 0;

    xq = cast_(x, T.x);

    for t = 0:TOTAL-1
        if t < N
            stageIn = xq(t+1);
        else
            stageIn = cast_(complex(0), T.x);
        end

        % ---- Stage 1 (delay depth 8) ----
        d     = 8;
        phase = mod(t, 2*d);
        if phase < d
            pre  = reg1(1);
            reg1 = [reg1(2:end), cast_(stageIn, T.reg1)];

            k     = mod(twCounter1, d);
            expnt = k * 1;                 % k * 2^(1-1)
            twCounter1 = twCounter1 + 1;
            if double(real(pre)) == 0 && double(imag(pre)) == 0
                out = cast_(complex(0), T.reg1);   % 0 * W = 0, skip rotation
            else
                w   = cast_(exp(-1j*2*pi*expnt/N), T.mult1);
                out = cast_(pre * w, T.reg1);       % multiply at T.mult1, requantize to T.reg1
            end
        else
            old   = reg1(1);
            sumv  = cast_(old + stageIn, T.reg1);   % word may grow here
            diffv = cast_(old - stageIn, T.reg1);
            reg1  = [reg1(2:end), diffv];            % feedback the diff
            out   = sumv;                             % sum exits now
        end
        stageIn = out;

        % ---- Stage 2 (delay depth 4) ----
        d     = 4;
        phase = mod(t, 2*d);
        if phase < d
            pre  = reg2(1);
            reg2 = [reg2(2:end), cast_(stageIn, T.reg2)];

            k     = mod(twCounter2, d);
            expnt = k * 2;                 % k * 2^(2-1)
            twCounter2 = twCounter2 + 1;
            if double(real(pre)) == 0 && double(imag(pre)) == 0
                out = cast_(complex(0), T.reg2);
            else
                w   = cast_(exp(-1j*2*pi*expnt/N), T.mult2);
                out = cast_(pre * w, T.reg2);
            end
        else
            old   = reg2(1);
            sumv  = cast_(old + stageIn, T.reg2);
            diffv = cast_(old - stageIn, T.reg2);
            reg2  = [reg2(2:end), diffv];
            out   = sumv;
        end
        stageIn = out;

        % ---- Stage 3 (delay depth 2) ----
        d     = 2;
        phase = mod(t, 2*d);
        if phase < d
            pre  = reg3(1);
            reg3 = [reg3(2:end), cast_(stageIn, T.reg3)];

            k     = mod(twCounter3, d);
            expnt = k * 4;                 % k * 2^(3-1)
            twCounter3 = twCounter3 + 1;
            if double(real(pre)) == 0 && double(imag(pre)) == 0
                out = cast_(complex(0), T.reg3);
            else
                w   = cast_(exp(-1j*2*pi*expnt/N), T.mult3);
                out = cast_(pre * w, T.reg3);
            end
        else
            old   = reg3(1);
            sumv  = cast_(old + stageIn, T.reg3);
            diffv = cast_(old - stageIn, T.reg3);
            reg3  = [reg3(2:end), diffv];
            out   = sumv;
        end
        stageIn = out;

        % ---- Stage 4 (delay depth 1, no twiddle) ----
        d     = 1;
        phase = mod(t, 2*d);
        if phase < d
            pre  = reg4(1);
            reg4 = [reg4(2:end), cast_(stageIn, T.reg4)];
            out  = pre;                     % pure pass-through
        else
            old   = reg4(1);
            sumv  = cast_(old + stageIn, T.reg4);
            diffv = cast_(old - stageIn, T.reg4);
            reg4  = [reg4(2:end), diffv];
            out   = sumv;
        end
        stageIn = out;

        if t >= LATENCY
            addr        = local_bitrev(outCount, log2(N));
            mem(addr+1) = cast_(stageIn, T.y);
            outCount    = outCount + 1;
        end
    end

    y = double(mem);   % natural-order result, delivered in parallel
end

function r = local_bitrev(idx, nbits)
%LOCAL_BITREV  Reverse the nbits-bit binary representation of idx.
    bstr = dec2bin(idx, nbits);
    r    = bin2dec(fliplr(bstr));
end
