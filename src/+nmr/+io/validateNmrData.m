function validateNmrData(nmrData)
% nmr.io.validateNmrData - Validate nmrData structure against spec
%
% Usage:
%   nmr.io.validateNmrData(nmrData);
%
% Throws error() if any required field is missing or has wrong type.
% See docs/nmr_data_spec.md for full specification.

    %% 1. Required fields existence
    requiredFields = {
        'raw.fid',      'raw.dim',       'raw.time', ...
        'params.bf',    'params.sw_hz',  'params.npts', ...
        'params.nucleus', 'params.ref_ppm', ...
        'proc.isFT',   'proc.isPhased', ...
        'info.vendor',  'info.source_path'
    };

    for i = 1:numel(requiredFields)
        checkNestedField(nmrData, requiredFields{i});
    end

    %% 2. Type checks
    if ~isnumeric(nmrData.raw.fid) || ~isa(nmrData.raw.fid, 'double')
        error('nmr:validate:fidType', 'raw.fid must be complex double, got %s', class(nmrData.raw.fid));
    end
    % P06 fix: detect truly real FID *and* complex-typed-but-zero-imaginary FID.
    % Old condition (~isreal && ~any(imag~=0)) was dead code: it never fired for
    % a genuine real double because isreal(real_array)==true -> ~isreal==false.
    if isreal(nmrData.raw.fid) || all(imag(nmrData.raw.fid(:)) == 0)
        nmr.util.log.warn('raw.fid has no imaginary component; expected complex FID from parser');
    end

    %% 2b. Physical validity: Inf/NaN and energy checks
    if any(~isfinite(nmrData.raw.fid(:)))
        nBad = sum(~isfinite(nmrData.raw.fid(:)));
        error('nmr:validate:fidInfNaN', ...
            'raw.fid contains %d non-finite values (Inf or NaN)', nBad);
    end
    fidRms = rms(abs(nmrData.raw.fid(:)));
    if fidRms == 0
        error('nmr:validate:fidAllZero', ...
            'raw.fid is all zeros (possible parser failure or empty acquisition)');
    end

    if ~isnumeric(nmrData.params.bf) || nmrData.params.bf <= 0
        error('nmr:validate:bf', 'params.bf must be positive, got %.4f', nmrData.params.bf);
    end

    if ~isnumeric(nmrData.params.sw_hz) || nmrData.params.sw_hz <= 0
        error('nmr:validate:sw', 'params.sw_hz must be positive, got %.4f', nmrData.params.sw_hz);
    end

    if ~islogical(nmrData.proc.isFT)
        error('nmr:validate:isFT', 'proc.isFT must be logical');
    end

    if ~islogical(nmrData.proc.isPhased)
        error('nmr:validate:isPhased', 'proc.isPhased must be logical');
    end

    %% 3. Dimension checks
    if nmrData.raw.dim == 1
        if size(nmrData.raw.fid, 2) ~= 1
            error('nmr:validate:dim1D', ...
                'raw.dim=1 but raw.fid has %d columns (expected 1)', size(nmrData.raw.fid, 2));
        end
    elseif nmrData.raw.dim == 2
        if size(nmrData.raw.fid, 2) <= 1
            error('nmr:validate:dim2D', ...
                'raw.dim=2 but raw.fid has %d columns (expected >1)', size(nmrData.raw.fid, 2));
        end
        % ADR-005: 2D data must carry all _f1 fields (params.*_f1 naming rule)
        required_f1 = {'bf_f1', 'sw_hz_f1', 'npts_f1', 'nucleus_f1', 'fnmode_f1', 'ref_ppm_f1'};
        for k = 1:numel(required_f1)
            if ~isfield(nmrData.params, required_f1{k})
                error('nmr:validate:missingF1Field', ...
                    '2D data is missing required F1 parameter: params.%s', required_f1{k});
            end
        end
        if nmrData.params.bf_f1 <= 0
            error('nmr:validate:bf_f1', 'params.bf_f1 must be positive, got %.4f', nmrData.params.bf_f1);
        end
        if nmrData.params.sw_hz_f1 <= 0
            error('nmr:validate:sw_f1', 'params.sw_hz_f1 must be positive, got %.4f', nmrData.params.sw_hz_f1);
        end
    end

    %% 4. Data point count
    if size(nmrData.raw.fid, 1) ~= nmrData.params.npts
        error('nmr:validate:npts', ...
            'size(raw.fid,1)=%d != params.npts=%d', ...
            size(nmrData.raw.fid, 1), nmrData.params.npts);
    end

    %% 5. Processing state initial values (for parser output)
    % Parser output should have isFT=false, isPhased=false
    % This is a soft check (warning, not error) since processed data may pass through
    if nmrData.proc.isFT
        nmr.util.log.warn('validateNmrData: proc.isFT is true (expected false for raw data)');
    end

    %% 6. ppm range sanity (P09: nucleusTable-based, covers 1H/13C/19F/31P/15N/etc.)
    % BF physical range is derived from gamma_rel: BF ~= gamma_rel x BF_1H.
    % 1H instrument range: ~60 MHz (oldest) - 1400 MHz (current frontier).
    ppmRange = nmrData.params.sw_hz / nmrData.params.bf;
    nucleus  = nmrData.params.nucleus;
    if nmr.util.nucleusTable.isKnown(nucleus)
        info = nmr.util.nucleusTable.get(nucleus);
        expectedPpmSpan = info.ppm_max - info.ppm_min;
        if ppmRange > expectedPpmSpan * 3
            nmr.util.log.warn( ...
                'Suspicious ppm range for %s: %.1f ppm (expected <=%.0f)', ...
                nucleus, ppmRange, expectedPpmSpan * 3);
        end
        % BF range: gamma_rel x [60, 1400] MHz
        bfMin = info.gamma_rel * 60;
        bfMax = info.gamma_rel * 1400;
        if nmrData.params.bf < bfMin || nmrData.params.bf > bfMax
            nmr.util.log.warn( ...
                'Suspicious BF for %s: %.1f MHz (expected %.0f-%.0f)', ...
                nucleus, nmrData.params.bf, bfMin, bfMax);
        end
    end

    %% 7. spec.ppm axis direction check (if FT already done)
    if isfield(nmrData, 'spec') && isfield(nmrData.spec, 'ppm') && numel(nmrData.spec.ppm) > 1
        if nmrData.spec.ppm(1) < nmrData.spec.ppm(end)
            error('nmr:validate:ppmDirection', ...
                'spec.ppm must be descending (high->low ppm, downfield->upfield), got %.2f->%.2f', ...
                nmrData.spec.ppm(1), nmrData.spec.ppm(end));
        end
    end

    nmr.util.log.debug('Validation passed: %d fields OK', numel(requiredFields));
end

%% --- Local functions ---

function checkNestedField(s, fieldPath)
    parts = strsplit(fieldPath, '.');
    current = s;
    for i = 1:numel(parts)
        if ~isstruct(current) || ~isfield(current, parts{i})
            error('nmr:validate:missingField', ...
                'Required field missing: %s', fieldPath);
        end
        current = current.(parts{i});
    end
end
