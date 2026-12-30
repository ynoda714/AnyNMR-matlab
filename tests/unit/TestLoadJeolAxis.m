classdef TestLoadJeolAxis < matlab.unittest.TestCase
% TestLoadJeolAxis - Position checks for the ppm axes of JEOL data
%
% The synthetic files follow the layout of JEOL Delta files, including the
% parameter table. A signal is placed at a known shift and must be found there.
% The real-data tests use the Rutin data set and are skipped without it.

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
            addpath(fullfile(root, 'tests', 'util'));
        end
    end

    methods (Test)
        function testSweepIsTheSampledWidth(testCase)
            % The table holds both the sampled width (X_SWEEP) and the narrower
            % display width (X_SWEEP_CLIPPED). The FID is sampled at X_SWEEP.
            d = nmr.io.loadJeol(testCase.makeFile1D(1000));
            testCase.verifyEqual(d.params.sw_hz, 5000, 'AbsTol', 1e-9);
            testCase.verifyEqual(d.raw.time(2) - d.raw.time(1), 1/5000, 'AbsTol', 1e-12);
        end

        function testPeakIsAtItsShift(testCase)
            d = nmr.processing.doFFT(nmr.io.loadJeol(testCase.makeFile1D(1000)));
            [~, k] = max(abs(d.spec.data));
            testCase.verifyEqual(d.spec.ppm(k), 5 + 1000/400, 'AbsTol', 0.01);
        end

        function testRealProtonShifts(testCase)
            % Rutin in DMSO-d6: phenol OH 12.6 ppm, DMSO 2.50 ppm
            d = testCase.loadRutin('qHNMR');
            d = nmr.processing.doFFT(d);
            testCase.verifyPeakNear(d, 12.6, 0.1);
            testCase.verifyPeakNear(d, 2.50, 0.05);
        end

        function testRealCarbonShifts(testCase)
            % Rutin in DMSO-d6: DMSO 39.5 ppm, carbonyl 177.4 ppm.
            % The instrument reference of this file is about 0.5 ppm high.
            d = testCase.loadRutin('13CNMR');
            d = nmr.processing.doFFT(d);
            testCase.verifyPeakNear(d, 39.5, 0.7);
            testCase.verifyPeakNear(d, 177.4, 0.7, 5);
        end

        function testTwoSectionPeakPosition(testCase)
            % (real_complex, real_complex), as COSY / HMBC: tiled, N-type
            d = nmr.io.loadJeol(testCase.makeFile2D([4 4], 300, 200));
            testCase.verifyEqual(size(d.raw.fid), [128, 64]);
            testCase.verifyPeak2D(d, 300, 200);
        end

        function testFourSectionPeakPosition(testCase)
            % (complex, complex), as HSQC: echo and anti-echo sections
            d = nmr.io.loadJeol(testCase.makeFile2D([3 3], 300, 200));
            testCase.verifyEqual(d.params.fnmode_f1, 'Echo-AntiEcho');
            testCase.verifyEqual(size(d.raw.fid), [128, 128]);
            testCase.verifyPeak2D(d, 300, 200);
        end

        function testFourSectionPlaneIsNotArrayed(testCase)
            % The named-block scan reads a name with the value of the next
            % item, so a converted HSQC can look like a legacy arrayed file.
            % The axis types (complex, complex) say it is a plane (J-03)
            d = nmr.io.loadJeol(testCase.makeFile2D([3 3], 300, 200, ...
                'legacyItems', true));
            testCase.verifyEqual(d.raw.dim, 2);
            testCase.verifyEqual(d.params.fnmode_f1, 'Echo-AntiEcho');
            testCase.verifyPeak2D(d, 300, 200);
        end

        function testLegacyItemsStillMakeOtherAxisTypesArrayed(testCase)
            % (real_complex, real_complex), as Bruker_Tir-1.jdf
            d = nmr.io.loadJeol(testCase.makeFile2D([4 4], 300, 200, ...
                'legacyItems', true));
            testCase.verifyEqual(d.raw.dim, 1);
            testCase.verifyEqual(size(d.raw.fid), [128, 64]);
        end

        function testUnsupportedLayoutErrors(testCase)
            testCase.verifyError( ...
                @() nmr.io.loadJeol(testCase.makeFile2D([1 1], 300, 200)), ...
                'nmr:io:loadJeol:unsupportedLayout');
        end

        function testProcessedSpectrumErrors(testCase)
            % A spectrum exported from JEOL Delta has its axis in ppm, not in
            % seconds, and must not be read as an FID
            path = testCase.makeFile1D(1000, 'dataUnit', [1 26]);
            testCase.verifyError(@() nmr.io.loadJeol(path), ...
                'nmr:io:loadJeol:unsupportedProcessed');
            testCase.verifyError(@() nmr.io.loadAuto(path), ...
                'nmr:io:loadJeol:unsupportedProcessed');
        end

        function testProcessedSpectrumWithoutSweepErrorsAsProcessed(testCase)
            % The reason given is the processed data, not a missing parameter
            path = testCase.makeFileProcessedNoSweep();
            testCase.verifyError(@() nmr.io.loadJeol(path), ...
                'nmr:io:loadJeol:unsupportedProcessed');
        end

        function testProcessedSpectrumInHzErrors(testCase)
            path = testCase.makeFile1D(1000, 'dataUnit', [241 13]);
            testCase.verifyError(@() nmr.io.loadJeol(path), ...
                'nmr:io:loadJeol:unsupportedProcessed');
        end

        function testOneDimensionalCentreFromTheTable(testCase)
            % Without the pulse program text, X_OFFSET still sets the centre
            path = testCase.makeFile1DWithoutText(1000);
            d = nmr.processing.doFFT(nmr.io.loadJeol(path));
            testCase.verifyEqual(d.params.ref_ppm, 5);
            testCase.verifyFalse(d.info.carrier_relative);
            [~, k] = max(abs(d.spec.data));
            testCase.verifyEqual(d.spec.ppm(k), 5 + 1000/400, 'AbsTol', 0.01);
        end

        function testBigEndianDataBlock(testCase)
            little = nmr.io.loadJeol(testCase.makeFile1D(1000));
            big = nmr.io.loadJeol(testCase.makeFile1D(1000, 'dataOrder', 'ieee-be'));
            testCase.verifyEqual(big.raw.fid, little.raw.fid);
            little = nmr.io.loadJeol(testCase.makeFile2D([3 3], 300, 200));
            big = nmr.io.loadJeol(testCase.makeFile2D([3 3], 300, 200, 'dataOrder', 'ieee-be'));
            testCase.verifyEqual(big.raw.fid, little.raw.fid);
        end

        function testDataBlockShorterThanThePlaneErrors(testCase)
            % The bytes after the data block must not be read as data
            path = testCase.makeFile2D([4 4], 300, 200);
            f = fopen(path, 'r+', 'ieee-be');
            fseek(f, 1288, 'bof');
            declared = fread(f, 1, 'uint64');
            fseek(f, 1288, 'bof');
            fwrite(f, declared - 8, 'uint64');
            fseek(f, 0, 'eof');
            fwrite(f, zeros(1, 1024, 'uint8'), 'uint8');
            fclose(f);
            testCase.verifyError(@() nmr.io.loadJeol(path), ...
                'nmr:io:loadJeol:truncatedData2D');
        end

        function testLastIndexZeroMeansOneRow(testCase)
            % One valid row is not a plane: the rest must not be read as data
            path = testCase.makeFile2D([4 4], 300, 200, 'validPoints', [128, 1]);
            testCase.verifyError(@() nmr.io.loadJeol(path), ...
                'nmr:io:validateNmrData:dim2D');
        end

        function testGroupDelayFromFilterParameters(testCase)
            % orders '2 54 73', factors '8 2': ((54-1)/16 + (73-1)/2)/2 = 19.66
            d = nmr.io.loadJeol(testCase.makeFile2D([4 4], 300, 200));
            testCase.verifyEqual(d.info.orig_header.grpdly, 19.65625, 'AbsTol', 1e-9);
        end

        function testGroupDelay1DIsTakenFromTheFilterParameters(testCase)
            % 19.66 points: the FID is shifted by 20 and the fraction is kept
            filtered = nmr.io.loadJeol(testCase.makeFilterFile({'TRUE', '2 54 73', '8  2'}));
            plain = nmr.io.loadJeol(testCase.makeFilterFile({'FALSE', '2 54 73', '8  2'}));
            testCase.verifyEqual(filtered.params.grpdly, 19.65625, 'AbsTol', 1e-9);
            testCase.verifyTrue(filtered.proc.grpdly_corrected);
            testCase.verifyTrue(filtered.proc.first_point_corr_skip);
            testCase.verifyEqual(filtered.raw.fid(1:end-20), plain.raw.fid(21:end));
            testCase.verifyEqual(filtered.raw.fid(end-19:end), zeros(20, 1));
        end

        function testFilteredPlaneSkipsFirstPointCorrection(testCase)
            filtered = nmr.io.loadJeol(testCase.makeFile2D([4 4], 300, 200));
            testCase.verifyTrue(filtered.proc.first_point_corr_skip);
            plain = nmr.io.loadJeol(testCase.makeFile2D([4 4], 300, 200, ...
                'digitalFilter', 'FALSE'));
            testCase.verifyFalse(plain.proc.first_point_corr_skip);
        end

        function testFilteredArraySkipsFirstPointCorrection(testCase)
            filtered = nmr.io.loadJeol(testCase.makeFileArrayed('TRUE'));
            testCase.verifyEqual(filtered.raw.dim, 1);
            testCase.verifyEqual(size(filtered.raw.fid), [128, 32]);
            testCase.verifyTrue(filtered.proc.first_point_corr_skip);
            plain = nmr.io.loadJeol(testCase.makeFileArrayed('FALSE'));
            testCase.verifyFalse(plain.proc.first_point_corr_skip);
        end

        function testInactiveFilterMeansNoDelay(testCase)
            path = testCase.makeFilterFile({'FALSE', '2 54 72', '8  2'});
            d = testCase.verifyWarningFree(@() nmr.io.loadJeol(path));
            testCase.verifyEqual(d.params.grpdly, 0);
            testCase.verifyFalse(d.proc.grpdly_corrected);
            % the first point is at t = 0, so the usual correction applies
            testCase.verifyFalse(d.proc.first_point_corr_skip);
        end

        function testMissingFilterParametersWarn(testCase)
            path = testCase.makeFile1D(1000);
            d = testCase.verifyWarning(@() nmr.io.loadJeol(path), ...
                'nmr:io:loadJeol:filterUnknown');
            testCase.verifyEqual(d.params.grpdly, 0);
            testCase.verifyFalse(d.proc.grpdly_corrected);
        end

        function testUnreadableFilterParametersWarn(testCase)
            % three stages announced, only one order and two factors given
            path = testCase.makeFilterFile({'TRUE', '3 54', '8  2'});
            d = testCase.verifyWarning(@() nmr.io.loadJeol(path), ...
                'nmr:io:loadJeol:filterUnknown');
            testCase.verifyEqual(d.params.grpdly, 0);
        end

        function testTextAndEnvelopeDoNotSetTheDelay(testCase)
            % The pulse program text says g: 63 and the envelope peaks at
            % point 64; the filter parameters still give 19.66
            path = testCase.makeFilterFile({'TRUE', '2 54 73', '8  2'}, ...
                64, 'r: 832( 831),g: 63');
            d = nmr.io.loadJeol(path);
            testCase.verifyEqual(d.params.grpdly, 19.65625, 'AbsTol', 1e-9);
        end

        function testRealCosyHasADiagonal(testCase)
            % In a COSY spectrum the strongest signals lie on the diagonal
            d = nmr.processing.doFFT2D(testCase.loadRutin('COSY'));
            [f2, f1] = testCase.strongest(d.spec.data, d.spec.hz, d.spec.hz_f1, 8);
            % The F1 window is narrower than F2, so signals may fold in F1
            sw1 = d.params.sw_hz_f1;
            offDiagonal = mod(f1 - f2 + sw1/2, sw1) - sw1/2;
            testCase.verifyEqual(offDiagonal, zeros(8, 1), 'AbsTol', 25);
        end

        function testRealArrayedIsInversionRecovery(testCase)
            % Seven FIDs, inverted at short delays: smooth fall and recovery
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            file = fullfile(root, 'data', 'external', 'MRRC_JEOL', '2D', 'Bruker_Tir-1.jdf');
            testCase.assumeTrue(isfile(file), 'Arrayed data not found (skip)');
            d = nmr.io.loadJeol(file);
            testCase.verifyEqual(size(d.raw.fid, 2), 7);
            amplitude = max(abs(d.raw.fid), [], 1);
            [~, k] = min(amplitude);
            testCase.verifyTrue(all(diff(amplitude(1:k)) < 0) && all(diff(amplitude(k:end)) > 0), ...
                mat2str(amplitude, 3));
        end

        function testPlaneCentresFromTheTable(testCase)
            % X_OFFSET = 5 ppm, Y_OFFSET = 85 ppm
            for axisType = {[4 4], [3 3]}
                d = nmr.processing.doFFT2D(nmr.io.loadJeol( ...
                    testCase.makeFile2D(axisType{1}, 300, 200)));
                testCase.verifyEqual(d.params.ref_ppm, 5);
                testCase.verifyEqual(d.params.ref_ppm_f1, 85);
                testCase.verifyFalse(d.info.carrier_relative);
                [p2, p1] = testCase.strongest(d.spec.data, d.spec.ppm, d.spec.ppm_f1, 1);
                testCase.verifyEqual(p2, 5 + 300/400, 'AbsTol', 0.07);
                testCase.verifyEqual(p1, 85 + 200/100, 'AbsTol', 0.3);
            end
        end

        function testRealHsqcCorrelations(testCase)
            % Rutin one-bond correlations (1H, 13C): methyl, two anomeric and
            % aromatic CH. The 13C reference of the data set is up to 1 ppm high.
            d = nmr.processing.doFFT2D(testCase.loadRutin('HSQC'));
            for pair = [1.00 4.39 5.35 7.54; 17.8 101.0 101.3 121.6]
                testCase.verifyCorrelation(d, pair(1), pair(2));
            end
        end

        function testRealHmbcCorrelation(testCase)
            % Rutin: rhamnose methyl protons to rhamnose C5 (68.3 ppm)
            d = nmr.processing.doFFT2D(testCase.loadRutin('HMBC'));
            testCase.verifyCorrelation(d, 1.00, 68.3);
        end

        function testRealCosyCrossPeak(testCase)
            % Rutin: aromatic H6' (7.54) couples to H5' (6.84), both directions
            d = nmr.processing.doFFT2D(testCase.loadRutin('COSY'));
            testCase.verifyCorrelation(d, 7.54, 6.84);
            testCase.verifyCorrelation(d, 6.84, 7.54);
        end
    end

    methods
        function path = makeFile2D(testCase, axisType, f2, f1, varargin)
            % One signal at (+f2, +f1) Hz, stored as JEOL Delta stores it
            folder = string(tempname);
            mkdir(folder);
            testCase.addTeardown(@() rmdir(folder, 's'));
            path = fullfile(folder, 'plane.jdf');

            % 'digitalFilter' and 'legacyItems' are taken here; the rest
            % goes to the writer
            filterFlag = 'TRUE';
            k = find(strcmp(varargin(1:2:end), 'digitalFilter'));
            if ~isempty(k)
                filterFlag = varargin{2*k};
                varargin(2*k-1:2*k) = [];
            end
            legacyItems = false;
            k = find(strcmp(varargin(1:2:end), 'legacyItems'));
            if ~isempty(k)
                legacyItems = varargin{2*k};
                varargin(2*k-1:2*k) = [];
            end

            nx = 128; ny = 64; sw2 = 2000; sw1 = 1000;
            t2 = (0:nx-1)' / sw2;
            t1 = (0:ny-1) / sw1;
            direct = exp(-2i*pi*f2*t2) .* exp(-t2/0.05);
            minus  = direct .* (exp(-2i*pi*f1*t1) .* exp(-t1/0.05));
            plus   = direct .* (exp( 2i*pi*f1*t1) .* exp(-t1/0.05));

            if isequal(axisType, [3 3])
                sections = {real(minus), imag(minus), real(plus), imag(plus)};
            else
                sections = {real(plus), imag(plus)};
            end
            payload = zeros(nx*ny, numel(sections));
            for s = 1:numel(sections)
                tiles = reshape(sections{s}, 32, nx/32, 32, ny/32);
                payload(:, s) = reshape(permute(tiles, [1 3 2 4]), [], 1);
            end
            params = { ...
                'X_POINTS', int32(nx), ''; ...
                'X_DOMAIN', '1H',      ''; ...
                'X_OFFSET', 5,         'ppm'; ...
                'X_FREQ',   400e6,     'Hz'; ...
                'X_SWEEP',  sw2,       'Hz'; ...
                'Y_POINTS', int32(ny), ''; ...
                'Y_DOMAIN', '13C',     ''; ...
                'Y_OFFSET', 85,        'ppm'; ...
                'Y_FREQ',   100e6,     'Hz'; ...
                'Y_SWEEP',  sw1,       'Hz'; ...
                'digital_filter', filterFlag, ''; ...
                'orders',   '2 54 73', ''; ...
                'factors',  '8  2',    ''};
            if legacyItems
                % Pairs of (name, value read for it by the 64-byte scan): the
                % scan takes the value of the following record. Together they
                % meet the legacy arrayed condition; the table keeps the
                % first record of each name, so the plane is unchanged
                params = [params; { ...
                    'X_OFFSET', 0,        ''; ...
                    'filler_a', 5,        ''; ...
                    'Y_OFFSET', 0,        ''; ...
                    'filler_b', 85,       ''; ...
                    'Y_FREQ',   0,        ''; ...
                    'filler_c', 100,      ''; ...
                    'X_POINTS', int32(0), ''; ...
                    'filler_d', int32(7), ''}];
            end
            writeSyntheticJdf(path, params, payload(:), 'points', [nx, ny], ...
                'axisType', axisType, 'dataFormat', 2, varargin{:});
        end

        function path = makeFileArrayed(testCase, filterFlag)
            % 32 FIDs of one signal: complex X axis, real Y axis
            folder = string(tempname);
            mkdir(folder);
            testCase.addTeardown(@() rmdir(folder, 's'));
            path = fullfile(folder, 'array.jdf');

            nx = 128; ny = 32; sw = 2000;
            t = (0:nx-1)' / sw;
            fid = exp(-2i*pi*300*t) .* exp(-t/0.05) .* linspace(1, 0.2, ny);
            sections = {real(fid), imag(fid)};
            payload = zeros(nx*ny, 2);
            for s = 1:2
                tiles = reshape(sections{s}, 32, nx/32, 32, ny/32);
                payload(:, s) = reshape(permute(tiles, [1 3 2 4]), [], 1);
            end
            params = { ...
                'X_DOMAIN', '1H',      ''; ...
                'X_OFFSET', 5,         'ppm'; ...
                'X_FREQ',   400e6,     'Hz'; ...
                'X_SWEEP',  sw,        'Hz'; ...
                'digital_filter', filterFlag, ''; ...
                'orders',   '2 54 73', ''; ...
                'factors',  '8  2',    ''};
            writeSyntheticJdf(path, params, payload(:), 'points', [nx, ny], ...
                'axisType', [3 1], 'dataFormat', 2);
        end

        function verifyPeak2D(testCase, d, f2, f1)
            d = nmr.processing.doFFT2D(d);
            [p2, p1] = testCase.strongest(d.spec.data, d.spec.hz, d.spec.hz_f1, 1);
            testCase.verifyEqual(p2, f2, 'AbsTol', 25, 'F2 position');
            testCase.verifyEqual(p1, f1, 'AbsTol', 25, 'F1 position');
        end

        function verifyCorrelation(testCase, d, f2, f1)
            % A maximum near (f2, f1) that is 8 times the median of its column
            % band, within 0.1 ppm in F2 and 1.5 ppm (13C) or 0.1 ppm (1H) in F1
            tol1 = 1.5;
            if strcmp(d.params.nucleus_f1, '1H'), tol1 = 0.1; end
            rows = abs(d.spec.ppm - f2) <= 0.1;
            cols = abs(d.spec.ppm_f1 - f1) <= tol1;
            magnitude = abs(d.spec.data);
            testCase.verifyGreaterThan(max(magnitude(rows, cols), [], 'all'), ...
                8 * median(magnitude(rows, :), 'all'), ...
                sprintf('No correlation at (%g, %g) ppm', f2, f1));
        end

        function [x, y] = strongest(~, data, axis2, axis1, count)
            % Positions of the count strongest separate maxima
            magnitude = abs(data);
            x = zeros(count, 1);
            y = zeros(count, 1);
            for k = 1:count
                [~, index] = max(magnitude(:));
                [i2, i1] = ind2sub(size(magnitude), index);
                x(k) = axis2(i2);
                y(k) = axis1(i1);
                magnitude(abs(axis2 - x(k)) < 60, abs(axis1 - y(k)) < 60) = 0;
            end
        end

        function path = makeFileProcessedNoSweep(testCase)
            folder = string(tempname);
            mkdir(folder);
            testCase.addTeardown(@() rmdir(folder, 's'));
            path = fullfile(folder, 'spectrum.jdf');
            writeSyntheticJdf(path, {'X_DOMAIN', '1H', ''}, zeros(128, 1), ...
                'dataUnit', [1 26]);
        end

        function path = makeFile1DWithoutText(testCase, offsetHz)
            path = testCase.makeFile1D(offsetHz);
            bytes = fileread_bytes(path);
            text = uint8('x_offset => 5[ppm];');
            f = fopen(path, 'w');
            fwrite(f, bytes(1:end-numel(text)), 'uint8');
            fclose(f);

            function b = fileread_bytes(file)
                h = fopen(file, 'r');
                b = fread(h, Inf, '*uint8');
                fclose(h);
            end
        end

        function path = makeFilterFile(testCase, filter, peakAt, text)
            % 1-D FID with the digital filter items {flag, orders, factors};
            % optionally a large point at index peakAt and trailing text
            folder = string(tempname);
            mkdir(folder);
            testCase.addTeardown(@() rmdir(folder, 's'));
            path = fullfile(folder, 'filtered.jdf');

            n = 4096;
            t = (0:n-1)' / 5000;
            fid = exp(2i*pi*1000*t) .* exp(-t/0.1);
            if nargin > 2, fid(peakAt) = 5; end
            payload = [real(fid); -imag(fid)];
            params = { ...
                'X_DOMAIN',       '1H',      ''; ...
                'X_OFFSET',       5,         'ppm'; ...
                'X_FREQ',         400e6,     'Hz'; ...
                'X_SWEEP',        5000,      'Hz'; ...
                'digital_filter', filter{1}, ''; ...
                'orders',         filter{2}, ''; ...
                'factors',        filter{3}, ''};
            writeSyntheticJdf(path, params, payload);
            if nargin > 3
                f = fopen(path, 'a');
                fwrite(f, text, 'char');
                fclose(f);
            end
        end

        function path = makeFile1D(testCase, offsetHz, varargin)
            folder = string(tempname);
            mkdir(folder);
            testCase.addTeardown(@() rmdir(folder, 's'));
            path = fullfile(folder, 'line.jdf');

            n = 4096;
            t = (0:n-1)' / 5000;
            fid = exp(2i*pi*offsetHz*t) .* exp(-t/0.1);
            % JEOL stores the imaginary part with the opposite sign
            payload = [real(fid); -imag(fid)];
            params = { ...
                'X_POINTS',        int32(n), ''; ...
                'X_DOMAIN',        '1H',     ''; ...
                'X_OFFSET',        5,        'ppm'; ...
                'X_FREQ',          400e6,    'Hz'; ...
                'X_SWEEP',         5000,     'Hz'; ...
                'X_SWEEP_CLIPPED', 4000,     'Hz'};
            writeSyntheticJdf(path, params, payload, varargin{:});
            % Pulse program text, the fallback for the centre
            f = fopen(path, 'a');
            fwrite(f, 'x_offset => 5[ppm];', 'char');
            fclose(f);
        end

        function d = loadRutin(testCase, experiment)
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            found = dir(fullfile(root, 'data', 'external', '*Rutin*', '*Rutin*', ...
                ['*_' experiment '_*.jdf']));
            testCase.assumeNotEmpty(found, 'Rutin data not found (skip)');
            d = nmr.io.loadJeol(fullfile(found(1).folder, found(1).name));
        end

        function verifyPeakNear(testCase, d, ppm, tol, ratio)
            % A magnitude within tol of ppm that is ratio (20) times the median
            if nargin < 5, ratio = 20; end
            magnitude = abs(d.spec.data);
            near = abs(d.spec.ppm - ppm) <= tol;
            testCase.verifyGreaterThan(max(magnitude(near)), ratio * median(magnitude), ...
                sprintf('No signal within %g ppm of %g ppm', tol, ppm));
        end
    end
end
