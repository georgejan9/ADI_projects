%SDF_FFT16_FL_MINIMIZE  Greedily shrink each fixed-point fraction length
%   as far as possible while keeping worst-case SQNR above a target,
%   then rewrites the 'fixed' case of sdf_fft16_types.m with the result.
%
%   Word length stays fixed at 32 bits per signal (matches the
%   showInstrumentationResults('-defaultDT', numerictype(1,32)) run
%   this started from); only FL is searched. Reducing FL grows a
%   signal's integer headroom (WL-FL) and shrinks its fraction — no
%   change is accepted unless every seed's SQNR stays above target, so
%   overflow-driven SQNR collapse is caught automatically.

clear; clc;

N        = 16;
nSeeds   = 100;
targetDB = 50;

if ~(license('test','fixed_point_toolbox') && ~isempty(ver('fixedpoint')))
    error('Fixed-Point Designer not available — cannot run this search.');
end

% Starting point: current (safe) FL values from sdf_fft16_types.m
fields = {'x','reg1','mult1','reg2','mult2','reg3','mult3','reg4','y'};
FL     = struct('x',29,'reg1',28,'mult1',30,'reg2',28,'mult2',30, ...
                 'reg3',27,'mult3',30,'reg4',27,'y',27);
WL     = 32;

% Fixed Monte Carlo test set, reused for every trial so comparisons are apples-to-apples
rng(0);
xTest = zeros(nSeeds, N);
for i = 1:nSeeds
    rng(i);
    xTest(i,:) = randn(1,N) + 1i*randn(1,N);
end

worstSQNR = @(FLtry) local_worst_sqnr(xTest, N, FLtry, WL);

fprintf('Baseline worst-case SQNR = %.2f dB\n', worstSQNR(FL));

for f = 1:numel(fields)
    fn = fields{f};
    improved = true;
    while improved
        trial = FL;
        trial.(fn) = trial.(fn) - 1;
        if trial.(fn) < 1
            break;
        end
        sq = worstSQNR(trial);
        if sq >= targetDB
            FL = trial;
            fprintf('  %-6s FL -> %2d   (worst-case SQNR = %.2f dB)\n', fn, FL.(fn), sq);
        else
            improved = false;
        end
    end
end

finalSQNR = worstSQNR(FL);
fprintf('\nFinal per-signal FL (WL = %d):\n', WL);
disp(FL);
fprintf('Final worst-case SQNR = %.2f dB (target %d dB)\n', finalSQNR, targetDB);

% ---- patch sdf_fft16_types.m 'fixed' case with the minimized FLs ----
typesFile = which('sdf_fft16_types.m');
if isempty(typesFile)
    typesFile = 'sdf_fft16_types.m';
end
src = fileread(typesFile);

newBlock = sprintf([ ...
    '        case ''fixed''\n' ...
    '            %% Minimized by sdf_fft16_fl_minimize.m: smallest per-signal FL\n' ...
    '            %% (WL fixed at %d) that keeps worst-case SQNR >= %d dB over %d seeds.\n' ...
    '            WL = %d;\n\n' ...
    '            T.x     = complex(fi(0, true, WL, %d));\n' ...
    '            T.reg1  = complex(fi(0, true, WL, %d));\n' ...
    '            T.mult1 = complex(fi(0, true, WL, %d));\n' ...
    '            T.reg2  = complex(fi(0, true, WL, %d));\n' ...
    '            T.mult2 = complex(fi(0, true, WL, %d));\n' ...
    '            T.reg3  = complex(fi(0, true, WL, %d));\n' ...
    '            T.mult3 = complex(fi(0, true, WL, %d));\n' ...
    '            T.reg4  = complex(fi(0, true, WL, %d));\n' ...
    '            T.y     = complex(fi(0, true, WL, %d));\n'], ...
    WL, targetDB, nSeeds, WL, ...
    FL.x, FL.reg1, FL.mult1, FL.reg2, FL.mult2, FL.reg3, FL.mult3, FL.reg4, FL.y);

pat = 'case ''fixed''.*?T\.y\s*=\s*complex\(fi\(0, true, WL, \d+\)\);\n';
newSrc = regexprep(src, pat, newBlock, 'once');

if strcmp(newSrc, src)
    warning('Could not locate the fixed-point case block to patch automatically. Paste the block above into sdf_fft16_types.m by hand.');
else
    fid = fopen(typesFile, 'w');
    fwrite(fid, newSrc);
    fclose(fid);
    fprintf('\nsdf_fft16_types.m patched with the minimized FL values.\n');
end

function sq = local_worst_sqnr(xTest, N, FL, WL)
    nSeeds = size(xTest,1);
    sqnrs  = zeros(1,nSeeds);
    for i = 1:nSeeds
        x = xTest(i,:);
        yExpected = fft(x, N);
        sigPower  = sum(abs(yExpected).^2);
        y = local_core_with_FL(x, FL, WL);
        err = y - yExpected;
        sqnrs(i) = 10*log10(sigPower / sum(abs(err).^2));
    end
    sq = min(sqnrs);
end

function y = local_core_with_FL(x, FL, WL)
%LOCAL_CORE_WITH_FL  Same math as sdf_fft16_core, but builds T locally
%   from a candidate FL struct instead of calling sdf_fft16_types, so
%   trial FL values can be tested without touching the real type file
%   until a final answer is chosen.
    T.x     = complex(fi(0, true, WL, FL.x));
    T.reg1  = complex(fi(0, true, WL, FL.reg1));
    T.mult1 = complex(fi(0, true, WL, FL.mult1));
    T.reg2  = complex(fi(0, true, WL, FL.reg2));
    T.mult2 = complex(fi(0, true, WL, FL.mult2));
    T.reg3  = complex(fi(0, true, WL, FL.reg3));
    T.mult3 = complex(fi(0, true, WL, FL.mult3));
    T.reg4  = complex(fi(0, true, WL, FL.reg4));
    T.y     = complex(fi(0, true, WL, FL.y));

    N       = 16;
    LATENCY = 15;
    TOTAL   = N + LATENCY;
    cast_   = @(v, ty) cast(v, 'like', ty);

    reg1 = repmat(cast_(complex(0), T.reg1), 1, 8);
    reg2 = repmat(cast_(complex(0), T.reg2), 1, 4);
    reg3 = repmat(cast_(complex(0), T.reg3), 1, 2);
    reg4 = repmat(cast_(complex(0), T.reg4), 1, 1);
    twCounter1 = 0; twCounter2 = 0; twCounter3 = 0;

    mem      = repmat(cast_(complex(0), T.y), 1, N);
    outCount = 0;
    xq       = cast_(x, T.x);

    for t = 0:TOTAL-1
        if t < N, stageIn = xq(t+1); else, stageIn = cast_(complex(0), T.x); end

        d = 8; phase = mod(t,2*d);
        if phase < d
            pre = reg1(1); reg1 = [reg1(2:end), cast_(stageIn, T.reg1)];
            k = mod(twCounter1,d); expnt = k*1; twCounter1 = twCounter1+1;
            if double(real(pre))==0 && double(imag(pre))==0
                out = cast_(complex(0), T.reg1);
            else
                w = cast_(exp(-1j*2*pi*expnt/N), T.mult1);
                out = cast_(pre*w, T.reg1);
            end
        else
            old = reg1(1); sumv = cast_(old+stageIn, T.reg1); diffv = cast_(old-stageIn, T.reg1);
            reg1 = [reg1(2:end), diffv]; out = sumv;
        end
        stageIn = out;

        d = 4; phase = mod(t,2*d);
        if phase < d
            pre = reg2(1); reg2 = [reg2(2:end), cast_(stageIn, T.reg2)];
            k = mod(twCounter2,d); expnt = k*2; twCounter2 = twCounter2+1;
            if double(real(pre))==0 && double(imag(pre))==0
                out = cast_(complex(0), T.reg2);
            else
                w = cast_(exp(-1j*2*pi*expnt/N), T.mult2);
                out = cast_(pre*w, T.reg2);
            end
        else
            old = reg2(1); sumv = cast_(old+stageIn, T.reg2); diffv = cast_(old-stageIn, T.reg2);
            reg2 = [reg2(2:end), diffv]; out = sumv;
        end
        stageIn = out;

        d = 2; phase = mod(t,2*d);
        if phase < d
            pre = reg3(1); reg3 = [reg3(2:end), cast_(stageIn, T.reg3)];
            k = mod(twCounter3,d); expnt = k*4; twCounter3 = twCounter3+1;
            if double(real(pre))==0 && double(imag(pre))==0
                out = cast_(complex(0), T.reg3);
            else
                w = cast_(exp(-1j*2*pi*expnt/N), T.mult3);
                out = cast_(pre*w, T.reg3);
            end
        else
            old = reg3(1); sumv = cast_(old+stageIn, T.reg3); diffv = cast_(old-stageIn, T.reg3);
            reg3 = [reg3(2:end), diffv]; out = sumv;
        end
        stageIn = out;

        d = 1; phase = mod(t,2*d);
        if phase < d
            pre = reg4(1); reg4 = [reg4(2:end), cast_(stageIn, T.reg4)]; out = pre;
        else
            old = reg4(1); sumv = cast_(old+stageIn, T.reg4); diffv = cast_(old-stageIn, T.reg4);
            reg4 = [reg4(2:end), diffv]; out = sumv;
        end
        stageIn = out;

        if t >= LATENCY
            addr = local_bitrev_ml(outCount, log2(N));
            mem(addr+1) = cast_(stageIn, T.y);
            outCount = outCount + 1;
        end
    end
    y = double(mem);
end

function r = local_bitrev_ml(idx, nbits)
    bstr = dec2bin(idx, nbits);
    r    = bin2dec(fliplr(bstr));
end
