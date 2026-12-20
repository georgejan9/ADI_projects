function T = sdf_fft16_types(dt)
%SDF_FFT16_TYPES  Type table for the SDF FFT-16 datapath.
%
%   T = SDF_FFT16_TYPES(dt) returns a struct with one field per named
%   signal in the pipeline, same pattern as fir_trans_types.m:
%
%       T.x                input sample
%       T.reg1 .. T.reg4   register / adder output at each of the 4 stages
%       T.mult1 .. T.mult3 twiddle-multiplier output between stages
%                          (stage 4 has no twiddle, so no T.mult4)
%       T.y                final output (after the parallel reorder stage)
%
%   dt is 'double', 'single', or 'fixed'.
%
%   Every field is a scalar COMPLEX template (not empty). sdf_fft16_core
%   casts every signal with cast(v, 'like', T.fieldName), same idiom as
%   the FIR filter's cast(x*b(k), 'like', T.multK) — the template's
%   values are never used, only its class/complexity/attributes, so
%   'like' pulls real inputs up to complex automatically and, for
%   'fixed', carries the numerictype (word length + fraction length)
%   along with no per-signal switch/case needed at cast time.
%
%   The 'fixed' case is not one global type. Word length is held fixed
%   at 32 bits for every signal, but the fraction length (the scaling,
%   i.e. the binary point position) is set per signal from
%   showInstrumentationResults(...,'-proposeFL','-defaultDT',
%   numerictype(1,32)) run against the double-precision datapath — so
%   WL - FL is that signal's own integer-bit budget, sized to its
%   actual observed dynamic range rather than a worst-case bound grown
%   by 1 bit per stage.

    switch dt
        case 'double'
            T.x     = complex(double(0));
            T.reg1  = complex(double(0));
            T.reg2  = complex(double(0));
            T.reg3  = complex(double(0));
            T.reg4  = complex(double(0));
            T.mult1 = complex(double(0));
            T.mult2 = complex(double(0));
            T.mult3 = complex(double(0));
            T.y     = complex(double(0));

        case 'single'
            T.x     = complex(single(0));
            T.reg1  = complex(single(0));
            T.reg2  = complex(single(0));
            T.reg3  = complex(single(0));
            T.reg4  = complex(single(0));
            T.mult1 = complex(single(0));
            T.mult2 = complex(single(0));
            T.mult3 = complex(single(0));
            T.y     = complex(single(0));

        case 'fixed'
            % Per-signal word length (WL) and fraction length (FL) taken
            % straight from showInstrumentationResults(...,'-proposeFL',
            % '-defaultDT',numerictype(1,32)) on the double-precision
            % MEX build. WL is 32 for every signal (that's what
            % '-defaultDT' fixed); FL is what the tool proposed per
            % signal from its logged min/max, so WL-FL is that signal's
            % integer-bit budget. Worst-case SQNR with these values
            % comes out well above the 50 dB target (see testbench).

            T.x     = complex(fi(0, true, 3+8, 8));   % xq:  int = 3 bits
            T.reg1  = complex(fi(0, true, 4+8, 8));   % reg1: int = 4 bits
            T.mult1 = complex(fi(0, true, 2+8, 8));   % w:    int = 2 bits
            T.reg2  = complex(fi(0, true, 4+8, 8));   % reg2: int = 4 bits
            T.mult2 = complex(fi(0, true, 2+8, 8));   % w:    int = 2 bits
            T.reg3  = complex(fi(0, true, 5+8, 8));   % reg3: int = 5 bits
            T.mult3 = complex(fi(0, true, 2+1, 1));   % w:    int = 2 bits
            T.reg4  = complex(fi(0, true, 5+7, 7));   % reg4: int = 5 bits
            T.y     = complex(fi(0, true, 5+7, 7));   % mem/y: int = 5 bits

        otherwise
            error('sdf_fft16_types:badType', 'dt must be ''double'', ''single'', or ''fixed''.');
    end
end
