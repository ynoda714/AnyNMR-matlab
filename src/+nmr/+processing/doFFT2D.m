function nmrData = doFFT2D(nmrData, varargin)
% nmr.processing.doFFT2D - Apply 2D FFT to FID matrix
%
% Usage:
%   nmrData = nmr.processing.doFFT2D(nmrData);
%   nmrData = nmr.processing.doFFT2D(nmrData, 'firstPointCorr', true);
%
% Options (Name-Value):
%   'firstPointCorr' (logical, true)  - divide first FID point by 2 before FFT
%                    (applied per column in F2, and per row in F1 after pairing)
%                    Default changed to true in M4.7 Phase B (ADR-013 / B-4).
%                    When it is not given and proc.first_point_corr_skip is
%                    true (digital filter delay removed), the F2 point is not
%                    halved; F1 is still halved (ADR-002 rev.2).
%
% Processing steps:
%   1. F2 FFT (acquisition dimension, dim 1) via flip(fftshift(fft(., [], 1)))
%   2. F1 combination:
%        States/States-TPPI: odd cols (cos-mod) + i*sin-mod (even cols) -> nF1/2 output
%        Echo-AntiEcho: S_echo + conj(S_antiEcho) -> correct frequency discrimination
%        QF-N: N-type direct detection; the F1 frequency sign is reversed
%        -> halves the F1 dimension (States/EA); full dimension kept (QF/TPPI)
%   3. F1 FFT (evolution dimension, dim 2) via flip(fftshift(fft(., [], 2)))
%   4. Build spec.ppm, spec.hz (F2) and spec.ppm_f1, spec.hz_f1 (F1) axes
%
% Axis convention (F2):
%   spec.hz  = linspace(sw_hz/2, -sw_hz/2, nF2)   -- index 1 = downfield
%   spec.ppm = spec.hz / bf + ref_ppm
%
% Axis convention (F1):
%   spec.hz_f1  = linspace(sw_hz_f1/2, -sw_hz_f1/2, nF1_out)
%   spec.ppm_f1 = spec.hz_f1 / bf_f1 + ref_ppm_f1
%
% Notes:
%   - raw.fid must be (nF2 x nF1_total) complex double (set by loadBruker/loadVarian/loadJeol)
%   - Input FID: proc.fid2D if present, else proc.fid (written by applyWindow
%     and zeroFill), else raw.fid
%   - For States/States-TPPI: nF1_total must be even; nF1_out = nF1_total / 2
%   - For Echo-AntiEcho: nF1_out = floor(nF1_total / 2); when nF1_total is odd the
%     unpaired last column is ignored with a warning
%   - For QF / QF-N / TPPI: nF1_out = nF1_total (no pairing step)
%   - Bruker TPPI: phase-alternate every other F1 row before FFT
%   - Sets proc.isFT = true after completion
%
% Requires:
%   nmrData.params.fnmode_f1  -- 'QF', 'QF-N', 'TPPI', 'States', 'States-TPPI', 'Echo-AntiEcho'
%   nmrData.params.sw_hz_f1   -- F1 spectral width (Hz)
%   nmrData.params.bf_f1      -- F1 base frequency (MHz)
%   nmrData.params.ref_ppm_f1 -- F1 reference offset (ppm)
%
% See also: nmr.processing.doFFT, nmr.processing.autoPhaseF1,
%           nmr.processing.applyWindow

    p = inputParser;
    addParameter(p, 'firstPointCorr', true, @islogical);  % B-4: default true (ADR-013)
    parse(p, varargin{:});
    fpCorr = p.Results.firstPointCorr;     % F1
    fpCorrF2 = fpCorr;

    % The loader sets this flag for the direct dimension only; an explicit
    % firstPointCorr wins (same rule as doFFT).
    if fpCorr && ...
            ismember('firstPointCorr', p.UsingDefaults) && ...
            isfield(nmrData.proc, 'first_point_corr_skip') && ...
            nmrData.proc.first_point_corr_skip
        fpCorrF2 = false;
    end

    if nmrData.raw.dim ~= 2
        error('nmr:processing:doFFT2D:not2D', ...
            'doFFT2D requires nmrData.raw.dim == 2 (got %d)', nmrData.raw.dim);
    end
    if ~isfield(nmrData.params, 'fnmode_f1')
        error('nmr:processing:doFFT2D:missingParams2', ...
            'nmrData.params.fnmode_f1 is required. Is this a 2D dataset?');
    end

    % Select FID source (priority: proc.fid2D > proc.fid > raw.fid)
    % proc.fid is written by applyWindow / zeroFill; proc.fid2D is a legacy path.
    if isfield(nmrData.proc, 'fid2D') && ~isempty(nmrData.proc.fid2D)
        fid = nmrData.proc.fid2D;
    elseif isfield(nmrData.proc, 'fid') && ~isempty(nmrData.proc.fid)
        fid = nmrData.proc.fid;
    else
        fid = nmrData.raw.fid;    % (nF2 x nF1)
    end

    [nF2, nF1] = size(fid);
    fnmode = nmrData.params.fnmode_f1;

    %% ---- Step 1: F2 FFT (along rows, dim 1) ----
    if fpCorrF2
        fid(1, :) = fid(1, :) / 2;
    end

    % Convention: index 1 = downfield (+sw/2 Hz)
    specF2 = flip(fftshift(fft(fid, [], 1), 1), 1);   % (nF2 x nF1)

    %% ---- Step 2: F1 combination and FFT (along columns, dim 2) ----
    switch upper(fnmode)
        case {'STATES', 'STATES-TPPI'}
            % States encoding: odd columns (1,3,5,...) contain cos-modulated
            % F1 signal; even columns (2,4,6,...) contain sin-modulated signal.
            % Combine BEFORE F2 FFT for correct phase: take cos and sin pairs
            % from the RAW FID, form complex F1 signal, then do F2 FFT.
            % However, since F2 FFT is linear, we can equivalently do F2 FFT
            % first and then combine: specF2_complex = cos_spec + i*sin_spec.
            if mod(nF1, 2) ~= 0
                error('nmr:processing:doFFT2D:oddF1States', ...
                    'States mode requires even number of F1 increments (got %d)', nF1);
            end
            cosSpec = specF2(:, 1:2:end);   % nF2 x (nF1/2)  -- after F2 FFT
            sinSpec = specF2(:, 2:2:end);   % nF2 x (nF1/2)
            % Form complex F1 signal from already-complex cos/sin spectra:
            % Use real(cos)-imag(sin) for real part, imag(cos)+real(sin) for imag
            % Equivalent to: f1signal = cosSpec + 1i * sinSpec (when both are
            % complex, but we actually want the hypercomplex combination):
            %   f1real = real(cosSpec) - imag(sinSpec);  (absorptive R)
            %   f1imag = imag(cosSpec) + real(sinSpec);  (dispersive D)
            % Standard NMR States combination: re-combine into hypercomplex by
            % treating cosSpec as "P" quadrature and sinSpec as "N" quadrature:
            f1signal = cosSpec + 1i .* sinSpec;   % nF2 x nF1_out, double+1i*double

            if fpCorr
                f1signal(:, 1) = f1signal(:, 1) / 2;
            end

            if strcmpi(fnmode, 'States-TPPI')
                % TPPI phase alternation on top of States pairing
                nF1out = size(f1signal, 2);
                phaseCorr = (-1).^(0:nF1out-1);   % +1, -1, +1, -1, ...
                f1signal = f1signal .* phaseCorr;
            end

            specF1F2 = flip(fftshift(fft(f1signal, [], 2), 2), 2);   % nF2 x nF1_out

        case 'TPPI'
            % Pure TPPI: phase-alternate every increment to shift aliased peaks
            % then treat as real transform (use fft of real-valued F1 signal)
            phaseCorr = (-1).^(0:nF1-1);   % +1, -1, +1, ...
            specF2tppi = specF2 .* phaseCorr;   % nF2 x nF1
            if fpCorr
                specF2tppi(:, 1) = specF2tppi(:, 1) / 2;
            end
            % FFT and take positive-frequency half (real transform)
            tmp = fftshift(fft(specF2tppi, [], 2), 2);
            % Keep full spectrum (TPPI gives real signal, but we keep complex for generality)
            specF1F2 = flip(tmp, 2);   % nF2 x nF1

        case 'ECHO-ANTIECHO'
            % Echo-AntiEcho (Bruker EA): combine paired rows using Bruker EA formula:
            %   S_EA(t1) = S_echo(t1) + conj(S_antiecho(t1))
            % Echo rows (odd columns 1,3,5,...) carry exp(-i*Omega1*t1) modulation.
            % AntiEcho rows (even columns 2,4,6,...) carry exp(+i*Omega1*t1) modulation.
            % Taking conj(antiEchoComp) converts exp(+i) -> exp(-i), so both components
            % add constructively at +Omega1 and the mirror peak at -Omega1 cancels.
            % Reference: Bruker TopSpin EA processing; Ernst et al. "Principles of NMR".
            if nF1 < 2
                error('nmr:processing:doFFT2D:oddF1Echo', ...
                    'Echo-AntiEcho mode requires at least one echo / anti-echo pair (got %d F1 column)', nF1);
            end
            if mod(nF1, 2) ~= 0
                % An unpaired last echo column has no anti-echo partner.
                warning('nmr:processing:doFFT2D:oddF1EchoDropped', ...
                    'Echo-AntiEcho: odd number of F1 increments (%d); the unpaired last one is ignored.', nF1);
            end
            nPairs       = floor(nF1 / 2);
            echoComp     = specF2(:, 1:2:2*nPairs);
            antiEchoComp = specF2(:, 2:2:2*nPairs);
            f1signal = echoComp + conj(antiEchoComp);   % Bruker EA formula: S_E + conj(S_AE)

            if fpCorr
                f1signal(:, 1) = f1signal(:, 1) / 2;
            end
            specF1F2 = flip(fftshift(fft(f1signal, [], 2), 2), 2);

        case 'QF-N'
            % N-type direct detection (JEOL COSY / HMBC, ADR-034): the F1
            % modulation is exp(-i*Omega1*t1), so the F1 frequency sign is
            % reversed. N*ifft(x) has the bins of fft(x) in reverse frequency.
            if fpCorr
                specF2(:, 1) = specF2(:, 1) / 2;
            end
            specF1F2 = flip(fftshift(ifft(specF2, [], 2) * nF1, 2), 2);

        otherwise   % QF, QSEQ, or unknown
            % Quadrature-free or undefined: straightforward FFT along F1
            if fpCorr
                specF2(:, 1) = specF2(:, 1) / 2;
            end
            specF1F2 = flip(fftshift(fft(specF2, [], 2), 2), 2);   % nF2 x nF1
    end

    %% ---- Step 3: Store spectrum ----
    nmrData.spec.data = specF1F2;

    %% ---- Step 4: Build F2 axes ----
    nF2out  = size(specF1F2, 1);
    sw_f2   = nmrData.params.sw_hz;
    bf_f2   = nmrData.params.bf;
    ref_f2  = nmrData.params.ref_ppm;

    nmrData.spec.hz  = linspace(sw_f2/2, -sw_f2/2, nF2out)';
    nmrData.spec.ppm = nmrData.spec.hz / bf_f2 + ref_f2;
    nmrData.params.npts = nF2out;

    %% ---- Step 5: Build F1 axes ----
    nF1out  = size(specF1F2, 2);
    sw_f1   = nmrData.params.sw_hz_f1;
    bf_f1   = nmrData.params.bf_f1;
    ref_f1  = nmrData.params.ref_ppm_f1;

    nmrData.spec.hz_f1  = linspace(sw_f1/2, -sw_f1/2, nF1out)';
    nmrData.spec.ppm_f1 = nmrData.spec.hz_f1 / bf_f1 + ref_f1;
    nmrData.params.npts_f1 = nF1out;

    %% ---- Update proc flags ----
    nmrData.proc.isFT = true;

    opParams = struct( ...
        'firstPointCorr', fpCorrF2, ...
        'firstPointCorrF1', fpCorr, ...
        'fnmode',  fnmode, ...
        'nF2_in',  nF2, ...
        'nF1_in',  nF1, ...
        'nF2_out', nF2out, ...
        'nF1_out', nF1out);

    entry.operation = 'FFT2D';
    entry.params    = opParams;
    entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS');
    if ~isfield(nmrData.proc, 'history') || isempty(nmrData.proc.history)
        nmrData.proc.history = entry;
    else
        nmrData.proc.history(end+1) = entry;
    end

    nmr.util.log.info('doFFT2D: %s mode applied (%dx%d -> %dx%d)', ...
        fnmode, nF2, nF1, nF2out, nF1out);
end
