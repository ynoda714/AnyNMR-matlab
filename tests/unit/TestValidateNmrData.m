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
            % 1H @ 400 MHz, 4000 Hz sw → ppm range 10 ppm (normal)
            d = testCase.makeNmrData('1H', 400.0, 4000.0);
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end

        function testValidate13CNoError(testCase)
            % 13C @ 100.62 MHz, 25000 Hz sw → ppm range ~250 ppm (normal)
            d = testCase.makeNmrData('13C', 100.62, 25000.0);
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end
    end

    %% --- P09: non-standard nuclei ---
    methods (Test)
        function testValidate19FNoError(testCase)
            % 19F @ 376.5 MHz (400 MHz instrument), sw 200 kHz (~531 ppm) — typical
            d = testCase.makeNmrData('19F', 376.5, 200000.0);
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end

        function testValidate31PNoError(testCase)
            % 31P @ 162.0 MHz (400 MHz instrument), sw 80 kHz (~494 ppm) — typical
            d = testCase.makeNmrData('31P', 162.0, 80000.0);
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end

        function testValidate15NNoError(testCase)
            % 15N @ 40.5 MHz (400 MHz instrument), sw 20 kHz (~494 ppm) — typical
            d = testCase.makeNmrData('15N', 40.5, 20000.0);
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end

        function testValidateUnknownNucleusNoError(testCase)
            % An unrecognized nucleus should silently skip the range check
            % (no error, no crash)
            d = testCase.makeNmrData('99Xx', 100.0, 50000.0);
            % validateNmrData will still run; unknown nucleus → skip ppm/BF check
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end
    end
end
