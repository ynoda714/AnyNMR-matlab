classdef TestValidateNmrData < matlab.unittest.TestCase
% TestValidateNmrData - Unit tests for nmr.io.validateNmrData (P09)
%
% Covers:
%   - 1H / 13C still pass (regression)
%   - 19F with plausible BF + ppm range passes without error
%   - 31P with plausible BF + ppm range passes without error
%   - Unknown nucleus skips check (no error)
%
% Usage:
%   results = runtests('TestValidateNmrData');

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    %% --- Helper ---
    methods (Access = private)
        function nmrData = makeNmrData(~, nucleus, bf_mhz, sw_hz, npts)
        % Build a minimal, valid nmrData for validateNmrData.
            if nargin < 5; npts = 512; end
            t = linspace(0, npts / sw_hz, npts)';
            fid = complex(cos(2*pi*100*t), sin(2*pi*100*t)) .* exp(-t / 0.5);

            nmrData.raw.fid              = fid;
            nmrData.raw.dim              = 1;
            nmrData.raw.time             = t;
            nmrData.params.bf            = bf_mhz;
            nmrData.params.sw_hz         = sw_hz;
            nmrData.params.npts          = npts;
            nmrData.params.nucleus       = nucleus;
            nmrData.params.ref_ppm       = 0;
            nmrData.proc.isFT            = false;
            nmrData.proc.isPhased        = false;
            nmrData.info.vendor          = 'Bruker';
            nmrData.info.source_path     = '/test';
        end
    end

    %% --- Regression: 1H / 13C still work (nucleusTable path) ---
    methods (Test)
        function testValidate1HNoError(testCase)
            % 1H @ 400 MHz, 4000 Hz sw 遶翫・ppm range 10 ppm (normal)
            d = testCase.makeNmrData('1H', 400.0, 4000.0);
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end

        function testValidate13CNoError(testCase)
            % 13C @ 100.62 MHz, 25000 Hz sw 遶翫・ppm range ~250 ppm (normal)
            d = testCase.makeNmrData('13C', 100.62, 25000.0);
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end
    end

    %% --- P09: non-standard nuclei ---
    methods (Test)
        function testValidate19FNoError(testCase)
            % 19F @ 376.5 MHz (400 MHz instrument), sw 200 kHz (~531 ppm) 遯ｶ繝ｻtypical
            d = testCase.makeNmrData('19F', 376.5, 200000.0);
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end

        function testValidate31PNoError(testCase)
            % 31P @ 162.0 MHz (400 MHz instrument), sw 80 kHz (~494 ppm) 遯ｶ繝ｻtypical
            d = testCase.makeNmrData('31P', 162.0, 80000.0);
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end

        function testValidate15NNoError(testCase)
            % 15N @ 40.5 MHz (400 MHz instrument), sw 20 kHz (~494 ppm) 遯ｶ繝ｻtypical
            d = testCase.makeNmrData('15N', 40.5, 20000.0);
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end

        function testValidateUnknownNucleusNoError(testCase)
            % An unrecognized nucleus should silently skip the range check
            % (no error, no crash)
            d = testCase.makeNmrData('99Xx', 100.0, 50000.0);
            % validateNmrData will still run; unknown nucleus 遶翫・skip ppm/BF check
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end
    end

    %% --- ADR-025: spectrum input mode ---
    methods (Test)
        function testSpectrumInputModeNoError(testCase)
            % proc.isFT=true + raw.fid=[] = spectrum input mode; must pass
            npts = 64;
            ppm  = linspace(10, 0, npts)';
            d    = testCase.makeNmrData('1H', 400.0, 4000.0, npts);
            d.raw.fid      = [];
            d.raw.time     = [];
            d.proc.isFT    = true;
            d.spec.data    = complex(randn(npts,1));
            d.spec.ppm     = ppm;
            d.spec.hz      = ppm * 400.0;
            d.params.npts  = npts;
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end

        function testSpectrumInputModeMissingSpecData(testCase)
            % Spectrum input mode without spec.data must throw
            npts = 64;
            d    = testCase.makeNmrData('1H', 400.0, 4000.0, npts);
            d.raw.fid   = [];
            d.raw.time  = [];
            d.proc.isFT = true;
            d.params.npts = npts;
            testCase.verifyError(@() nmr.io.validateNmrData(d), ...
                'nmr:io:validateNmrData:specDataMissing');
        end

        function testSpectrumInputModeMissingSpecPpm(testCase)
            % Spectrum input mode without spec.ppm must throw
            npts = 64;
            d    = testCase.makeNmrData('1H', 400.0, 4000.0, npts);
            d.raw.fid      = [];
            d.raw.time     = [];
            d.proc.isFT    = true;
            d.spec.data    = complex(randn(npts,1));
            d.params.npts  = npts;
            if isfield(d, 'spec') && isfield(d.spec, 'ppm')
                d.spec = rmfield(d.spec, 'ppm');
            end
            testCase.verifyError(@() nmr.io.validateNmrData(d), ...
                'nmr:io:validateNmrData:specPpmMissing');
        end

        function testSpectrumInputModeNptsMismatch(testCase)
            % numel(spec.data) must match params.npts in spectrum input mode
            npts = 64;
            d    = testCase.makeNmrData('1H', 400.0, 4000.0, npts);
            d.raw.fid      = [];
            d.raw.time     = [];
            d.proc.isFT    = true;
            d.spec.data    = complex(randn(npts+10, 1));  % wrong size
            d.spec.ppm     = linspace(10, 0, npts)';
            d.spec.hz      = d.spec.ppm * 400.0;
            d.params.npts  = npts;
            testCase.verifyError(@() nmr.io.validateNmrData(d), ...
                'nmr:io:validateNmrData:nptsSpectrum');
        end

        function testSpectrumInputModeNoSpecField(testCase)
            % Spectrum input mode: spec field itself absent 遶翫・specDataMissing
            npts = 64;
            d    = testCase.makeNmrData('1H', 400.0, 4000.0, npts);
            d.raw.fid   = [];
            d.raw.time  = [];
            d.proc.isFT = true;
            d.params.npts = npts;
            % Remove spec entirely (makeNmrData does not create spec, so just
            % ensure it's not present)
            if isfield(d, 'spec')
                d = rmfield(d, 'spec');
            end
            testCase.verifyError(@() nmr.io.validateNmrData(d), ...
                'nmr:io:validateNmrData:specDataMissing');
        end
    end

    %% --- ADR-026: extended vendor validation ---
    methods (Test)
        function testJcampDxVendorAccepted(testCase)
            % info.vendor='JCAMP-DX' must be valid
            npts = 64;
            d    = testCase.makeNmrData('1H', 400.0, 4000.0, npts);
            d.info.vendor = 'JCAMP-DX';
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end

        function testNmrMlVendorAccepted(testCase)
            % info.vendor='nmrML' must be valid
            npts = 64;
            d    = testCase.makeNmrData('1H', 400.0, 4000.0, npts);
            d.info.vendor = 'nmrML';
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end

        function testUnknownVendorRejected(testCase)
            % info.vendor with unknown value must throw
            npts = 64;
            d    = testCase.makeNmrData('1H', 400.0, 4000.0, npts);
            d.info.vendor = 'SomeUnknownVendor';
            testCase.verifyError(@() nmr.io.validateNmrData(d), ...
                'nmr:io:validateNmrData:unknownVendor');
        end

        function testOrigVendorCharAccepted(testCase)
            % info.orig_vendor as char must pass
            npts = 64;
            d    = testCase.makeNmrData('1H', 400.0, 4000.0, npts);
            d.info.vendor       = 'JCAMP-DX';
            d.info.orig_vendor  = 'SDBS';
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end

        function testOrigVendorNonCharRejected(testCase)
            % info.orig_vendor must be char; numeric must throw
            npts = 64;
            d    = testCase.makeNmrData('1H', 400.0, 4000.0, npts);
            d.info.vendor       = 'JCAMP-DX';
            d.info.orig_vendor  = 123;   % wrong type
            testCase.verifyError(@() nmr.io.validateNmrData(d), ...
                'nmr:io:validateNmrData:origVendorType');
        end
    end

    %% --- ADR-027: assignments validation ---
    methods (Test)
        function testValidAssignmentsNoError(testCase)
        % validateNmrData must accept a correctly structured assignments array.
            npts = 64;
            d    = testCase.makeNmrData('1H', 400.0, 4000.0, npts);
            d.assignments(1).peak_id    = 'ppm_3.45';
            d.assignments(1).atom_label = 'H3a';
            d.assignments(1).source     = 'manual';
            d.assignments(1).notes      = '';
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end

        function testAssignmentsMissingFieldErrors(testCase)
        % validateNmrData must throw when a required assignments field is absent.
            npts = 64;
            d    = testCase.makeNmrData('1H', 400.0, 4000.0, npts);
            d.assignments(1).peak_id    = 'ppm_3.45';
            d.assignments(1).atom_label = 'H3a';
            d.assignments(1).source     = 'manual';
            % 'notes' is intentionally omitted
            testCase.verifyError(@() nmr.io.validateNmrData(d), ...
                'nmr:io:validateNmrData:assignmentsMissingField');
        end

        function testAssignmentsWrongFieldTypeErrors(testCase)
        % validateNmrData must throw when an assignments field has wrong type (non-char).
            npts = 64;
            d    = testCase.makeNmrData('1H', 400.0, 4000.0, npts);
            d.assignments(1).peak_id    = 'ppm_3.45';
            d.assignments(1).atom_label = 'H3a';
            d.assignments(1).source     = 42;  % numeric instead of char (ADR-027 violation)
            d.assignments(1).notes      = '';
            testCase.verifyError(@() nmr.io.validateNmrData(d), ...
                'nmr:io:validateNmrData:assignmentsFieldType');
        end

        function testAssignmentsSecondEntryCorruptErrors(testCase)
        % validateNmrData must scan ALL entries; a corrupt second entry must trigger an error.
            npts = 64;
            d    = testCase.makeNmrData('1H', 400.0, 4000.0, npts);
            d.assignments(1).peak_id    = 'ppm_3.45';
            d.assignments(1).atom_label = 'H3a';
            d.assignments(1).source     = 'manual';
            d.assignments(1).notes      = '';
            d.assignments(2).peak_id    = 'ppm_7.24';
            d.assignments(2).atom_label = 'Ph';
            d.assignments(2).source     = 'manual';
            d.assignments(2).notes      = '';
            % Corrupt the second entry: wrong type for 'source'
            d.assignments(2).source = 0;
            testCase.verifyError(@() nmr.io.validateNmrData(d), ...
                'nmr:io:validateNmrData:assignmentsFieldType');
        end
    end
end
