classdef TestSampleData < matlab.unittest.TestCase
% TestSampleData - The bundled synthetic data loads and shows the designed peaks.

    properties (Constant)
        ROOT  = fileparts(fileparts(fileparts(mfilename('fullpath'))))
        FILES = {'bruker_1h/1/acqus', 'bruker_1h/1/fid', ...
                 'bruker_cosy/1/acqus', 'bruker_cosy/1/acqu2s', 'bruker_cosy/1/ser'}
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            import matlab.unittest.fixtures.PathFixture
            testCase.applyFixture(PathFixture(fullfile(testCase.ROOT, 'src')));
            testCase.applyFixture(PathFixture(fullfile(testCase.ROOT, 'scripts')));
        end
    end

    methods (Test)
        function bundledFilesAreSmall(testCase)
            total = 0;
            for k = 1:numel(testCase.FILES)
                info = dir(fullfile(testCase.ROOT, 'data', 'sample', testCase.FILES{k}));
                testCase.assertNumElements(info, 1, testCase.FILES{k});
                total = total + info.bytes;
            end
            testCase.verifyLessThanOrEqual(total, 700 * 1024);
        end

        function generatorReproducesBundledFiles(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            tmp = testCase.applyFixture(TemporaryFolderFixture);
            make_sample_data(tmp.Folder);
            for k = 1:numel(testCase.FILES)
                made    = readBytes(fullfile(tmp.Folder, testCase.FILES{k}));
                bundled = readBytes(fullfile(testCase.ROOT, 'data', 'sample', testCase.FILES{k}));
                testCase.verifyTrue(isequal(made, bundled), testCase.FILES{k});
            end
        end

        function generatorKeepsGlobalRandomState(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            tmp = testCase.applyFixture(TemporaryFolderFixture);
            before = rng;
            make_sample_data(tmp.Folder);
            testCase.verifyEqual(rng, before);
        end

        function oneDimensionalPeaks(testCase)
            d = nmr.io.loadAuto(fullfile(testCase.ROOT, 'data', 'sample', 'bruker_1h', '1'));
            testCase.verifyEqual(d.info.vendor, 'Bruker');
            testCase.verifyEqual(d.params.nucleus, '1H');
            d = nmr.processing.applyWindow(d, 'em', 'lb', 0.3);
            d = nmr.processing.zeroFill(d, 'factor', 2);
            d = nmr.processing.doFFT(d);
            d = nmr.processing.autoPhase(d);
            d = nmr.processing.correctBaseline(d);
            d = nmr.processing.pickPeaks(d);

            for ppm = [0 1.2 3.6 7.3]
                testCase.verifyLessThan(min(abs(d.peaks.ppm - ppm)), 0.03, ...
                    sprintf('No peak near %.2f ppm', ppm));
            end

            ratio = area(d, 3.6) / area(d, 1.2);
            testCase.verifyEqual(ratio, 2/3, 'RelTol', 0.1);
        end

        function cosyPeaks(testCase)
            d = nmr.io.loadAuto(fullfile(testCase.ROOT, 'data', 'sample', 'bruker_cosy', '1'));
            testCase.verifyEqual(d.raw.dim, 2);
            testCase.verifyEqual(d.params.fnmode_f1, 'QF');
            d = nmr.processing.doFFT2D(d);

            diagonal = arrayfun(@(p) height2d(d, p, p), [0 1.2 3.6 7.3]);
            cross    = [height2d(d, 1.2, 3.6), height2d(d, 3.6, 1.2)];
            empty    = [height2d(d, 7.3, 1.2), height2d(d, 1.2, 7.3), height2d(d, 3.6, 7.3)];

            floorLevel = median(abs(d.spec.data(:)));
            testCase.verifyGreaterThan(min([diagonal cross]), 10 * floorLevel);
            testCase.verifyLessThan(max(empty), 0.3 * min(cross));
        end
    end
end

function bytes = readBytes(file)
    fid = fopen(file, 'r');
    assert(fid > 0, 'Cannot open %s', file);
    closer = onCleanup(@() fclose(fid));
    bytes = fread(fid, Inf, '*uint8');
end

function a = area(d, ppm)
    in = abs(d.spec.ppm - ppm) <= 0.1;
    a = sum(real(d.spec.data(in)));
end

function h = height2d(d, ppmF2, ppmF1)
    block = d.spec.data(abs(d.spec.ppm - ppmF2) <= 0.1, abs(d.spec.ppm_f1 - ppmF1) <= 0.1);
    h = max(abs(block(:)));
end
