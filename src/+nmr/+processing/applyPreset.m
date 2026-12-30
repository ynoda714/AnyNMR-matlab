function nmrData = applyPreset(nmrData, presetName, varargin)
% nmr.processing.applyPreset - Apply a named processing preset pipeline
%
% Usage:
%   nmrData = nmr.processing.applyPreset(nmrData, 'standard_1H');
%   nmrData = nmr.processing.applyPreset(nmrData, 'water_suppressed_1H');
%   nmrData = nmr.processing.applyPreset(nmrData, '2D_homonuclear');
%
% Presets:
%   'standard_1H'         - zg/zg30 system standard 1H
%                           (lb=0.3, method='deriv', zeroFill x2, poly baseline)
%   'water_suppressed_1H' - noesypr1d/presat/metnoesy/zgpr water-suppressed 1H
%                           (lb=0.3, method='abs', nStart=4, penalty=0.5,
%                            als baseline, excludeRegions=[4.2 5.2])
%   'standard_13C'        - s2pul/dept 13C
%                           (lb=2.0, method='deriv', snip baseline)
%   'high_res_1H'         - high-resolution 1H for qNMR
%                           (lb=0.1, zeroFill x4, method='abs', poly degree=5)
%   'standard_19F'        - 19F experiments
%                           (lb=1.0, method='deriv', snip baseline)
%   '2D_homonuclear'      - COSY/NOESY/TOCSY
%                           (lb=0.5, zeroFill x2; no phase/baseline/peaks)
%   '2D_heteronuclear'    - HSQC/HMBC/15N-HSQC
%                           (lb=0.5, zeroFill x2; no phase/baseline/peaks)
%
% Options (Name-Value):
%   'SkipPreFFT'  (logical, false) - skip applyWindow/zeroFill/doFFT steps.
%                 Auto-set when proc.isFT is already true.
%   'SkipPhase'   (logical, false) - skip autoPhase step.
%                 Auto-set when proc.isPhased is already true.
%
% Pipeline:
%   1D: applyWindow('em') -> zeroFill -> doFFT -> autoPhase -> correctBaseline -> pickPeaks
%   2D: applyWindow('em') -> zeroFill -> doFFT2D  (phase/baseline/peaks are skipped)
%
% Notes:
%   - Pre-FFT steps (applyWindow/zeroFill/doFFT) are skipped when proc.isFT = true
%   - autoPhase is skipped when proc.isPhased = true
%   - All operations are recorded in proc.history
%   - For 'water_suppressed_1H', pass 'YLimFraction', 0.1 separately to
%     plotSpectrum1D to clip the residual water peak in the display
%
% See also: nmr.processing.applyWindow, nmr.processing.zeroFill,
%           nmr.processing.doFFT, nmr.processing.autoPhase,
%           nmr.processing.correctBaseline, nmr.processing.pickPeaks

    validPresets = {'standard_1H', 'water_suppressed_1H', 'standard_13C', ...
                    'high_res_1H', 'standard_19F', '2D_homonuclear', '2D_heteronuclear'};
    if ~ischar(presetName) && ~isstring(presetName)
        error('nmr:processing:applyPreset:invalidInput', ...
            'presetName must be a character vector or string.');
    end
    presetName = char(presetName);
    if ~any(strcmp(presetName, validPresets))
        error('nmr:processing:applyPreset:unknownPreset', ...
            'Unknown preset ''%s''. Valid presets: %s', ...
            presetName, strjoin(validPresets, ', '));
    end

    p = inputParser;
    addParameter(p, 'SkipPreFFT', false, @islogical);
    addParameter(p, 'SkipPhase',  false, @islogical);
    parse(p, varargin{:});

    skipPreFFT = p.Results.SkipPreFFT || nmrData.proc.isFT;
    skipPhase  = p.Results.SkipPhase  || nmrData.proc.isPhased;

    is2D = (nmrData.raw.dim == 2);

    % Warn on preset/dim mismatch
    is2DPreset = any(strcmp(presetName, {'2D_homonuclear', '2D_heteronuclear'}));
    if is2D && ~is2DPreset
        nmr.util.log.warn('applyPreset: using 1D preset ''%s'' on 2D data (dim=2)', presetName);
    elseif ~is2D && is2DPreset
        nmr.util.log.warn('applyPreset: using 2D preset ''%s'' on 1D data (dim=1)', presetName);
    end

    % --- Resolve preset parameters ---
    switch presetName
        case 'standard_1H'
            lb       = 0.3;
            zfFactor = 2;
            phMethod = 'deriv';  nStart = 1;  penalty = 1;
            blMethod = 'poly';   blDegree = 2;
            pkMinProm = 0.01;    pkExclude = [];

        case 'water_suppressed_1H'
            lb       = 0.3;
            zfFactor = 2;
            phMethod = 'abs';    nStart = 4;  penalty = 0.5;
            blMethod = 'als';    blDegree = 2;
            pkMinProm = 0.001;   pkExclude = [4.2 5.2];

        case 'standard_13C'
            lb       = 2.0;
            zfFactor = 2;
            phMethod = 'deriv';  nStart = 1;  penalty = 1;
            blMethod = 'snip';   blDegree = 2;
            pkMinProm = 0.01;    pkExclude = [];

        case 'high_res_1H'
            lb       = 0.1;
            zfFactor = 4;
            phMethod = 'abs';    nStart = 2;  penalty = 1;
            blMethod = 'poly';   blDegree = 5;
            pkMinProm = 0.005;   pkExclude = [];

        case 'standard_19F'
            lb       = 1.0;
            zfFactor = 2;
            phMethod = 'deriv';  nStart = 1;  penalty = 1;
            blMethod = 'snip';   blDegree = 2;
            pkMinProm = 0.01;    pkExclude = [];

        case '2D_homonuclear'
            lb       = 0.5;
            zfFactor = 2;
            phMethod = 'deriv';  nStart = 1;  penalty = 1;
            blMethod = 'poly';   blDegree = 2;
            pkMinProm = 0.02;    pkExclude = [];

        case '2D_heteronuclear'
            lb       = 0.5;
            zfFactor = 2;
            phMethod = 'deriv';  nStart = 1;  penalty = 1;
            blMethod = 'poly';   blDegree = 2;
            pkMinProm = 0.02;    pkExclude = [];
    end

    nmr.util.log.info('applyPreset: applying ''%s''', presetName);

    % --- Step 1-3: Pre-FFT processing ---
    if ~skipPreFFT
        nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', lb);
        nmrData = nmr.processing.zeroFill(nmrData, 'factor', zfFactor);
        if is2D
            nmrData = nmr.processing.doFFT2D(nmrData);
        else
            nmrData = nmr.processing.doFFT(nmrData);
        end
    else
        nmr.util.log.info('applyPreset: pre-FFT steps skipped (proc.isFT=true)');
    end

    % --- Step 4: Phase correction (1D only) ---
    if ~is2D
        if ~skipPhase
            % Pass only settings that differ from the defaults, so that
            % autoPhase can choose its method for the data (ADR-035).
            phArgs = {};
            if ~(strcmp(phMethod, 'deriv') && nStart == 1 && penalty == 1)
                phArgs = {'method', phMethod, 'nStart', nStart, 'penalty', penalty};
            end
            nmrData = nmr.processing.autoPhase(nmrData, phArgs{:});
        else
            nmr.util.log.info('applyPreset: phase correction skipped (proc.isPhased=true)');
        end
    end

    % --- Step 5: Baseline correction (1D only) ---
    if ~is2D
        if strcmp(blMethod, 'poly')
            nmrData = nmr.processing.correctBaseline(nmrData, ...
                'method', blMethod, 'degree', blDegree);
        else
            nmrData = nmr.processing.correctBaseline(nmrData, 'method', blMethod);
        end
    end

    % --- Step 6: Peak picking (1D only) ---
    if ~is2D
        if isempty(pkExclude)
            nmrData = nmr.processing.pickPeaks(nmrData, 'minProm', pkMinProm);
        else
            nmrData = nmr.processing.pickPeaks(nmrData, ...
                'minProm', pkMinProm, 'excludeRegions', pkExclude);
        end
    end

    nmr.util.log.info('applyPreset: ''%s'' complete', presetName);
end
