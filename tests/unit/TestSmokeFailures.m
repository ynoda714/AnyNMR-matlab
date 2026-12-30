classdef TestSmokeFailures < matlab.unittest.TestCase
% TestSmokeFailures - A smoke test that catches a failure must still end in an error.
%
%   Each smoke test is copied into a temporary project that holds data it
%   cannot read, so no real data is needed.

    properties (Constant)
        ROOT = fileparts(fileparts(fileparts(mfilename('fullpath'))))
    end

    properties
        Project
    end

    methods (TestClassSetup)
        function addSource(testCase)
            import matlab.unittest.fixtures.PathFixture
            testCase.applyFixture(PathFixture(fullfile(testCase.ROOT, 'src'), ...
                'IncludingSubfolders', true));
        end
    end

    methods (TestMethodSetup)
        function makeProject(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            import matlab.unittest.fixtures.CurrentFolderFixture
            tmp = testCase.applyFixture(TemporaryFolderFixture);
            testCase.Project = tmp.Folder;
            mkdir(fullfile(testCase.Project, 'tests', 'smoke'));
            testCase.applyFixture(CurrentFolderFixture(testCase.Project));
        end
    end

    methods (Test)
        function mtbls387ReportsUnreadableData(testCase)
            testCase.verifySmokeFails('test_load_mtbls387_smoke');
        end

        function nmrshiftdb2ReportsAnUnreadableFile(testCase)
            testCase.writeFile('data/external/nmrshiftdb2/20121623_ethanol_1H.jcamp', 'not JCAMP');
            testCase.verifySmokeFails('test_load_nmrshiftdb2_smoke');
        end

        function multigenReportsAnUnreadableEntry(testCase)
            mkdir(fullfile(testCase.Project, 'data', 'external', 'MRRC_Bruker', 'TOPSPIN-2.1', '2'));
            testCase.verifySmokeFails('test_load_bruker_multigen_smoke');
        end

        function jcampdxReportsAnUnreadableIupacFile(testCase)
            synth = 'data/synthetic/jcampdx/';
            testCase.writeFile([synth 'synth_1H_500MHz_ethanol.jdx'], ...
                spectrumText('1H', 500, 12, 8192));
            testCase.writeFile([synth 'synth_13C_125MHz_caffeine.jdx'], ...
                spectrumText('13C', 125, 200, 16384));
            testCase.writeFile([synth 'synth_1H_300MHz_fid.jdx'], fidText('1H', 300, 16384));
            testCase.writeFile([synth 'synth_1H_400MHz_asdf_sqz.jdx'], ...
                spectrumText('1H', 400, 20, 16384));
            testCase.writeFile('data/external/iupac_jcampdx/BRUKAFFN.DX', 'not JCAMP');
            testCase.verifySmokeFails('test_load_jcampdx_smoke');
        end
    end

    methods (Access = private)
        function verifySmokeFails(testCase, name)
            import matlab.unittest.fixtures.PathFixture
            folder = fullfile(testCase.Project, 'tests', 'smoke');
            copyfile(fullfile(testCase.ROOT, 'tests', 'smoke', [name '.m']), folder);
            testCase.applyFixture(PathFixture(folder));
            testCase.assertTrue(startsWith(which(name), testCase.Project), which(name));
            testCase.verifyError(@() feval(name), 'test:failed');
        end

        function writeFile(testCase, relative, text)
            file = fullfile(testCase.Project, relative);
            if ~isfolder(fileparts(file)), mkdir(fileparts(file)); end
            fid = fopen(file, 'w');
            testCase.assertGreaterThan(fid, 0);
            closer = onCleanup(@() fclose(fid));
            fwrite(fid, text, 'char');
        end
    end
end

function text = spectrumText(nucleus, bf, ppmMax, n)
    y = round(1000 ./ (1 + (((1:n) - n/2) / 5).^2));
    text = jcampText('NMR SPECTRUM', nucleus, bf, 'PPM', ppmMax, 0, y);
end

function text = fidText(nucleus, bf, n)
    t = 0:n-1;
    y = round(1000 * exp(-t / (n/6)) .* cos(2*pi*t/16));
    text = jcampText('NMR FID', nucleus, bf, 'SECONDS', 0, 1, y);
end

function text = jcampText(dataType, nucleus, bf, units, firstX, lastX, y)
    n = numel(y);
    x = linspace(firstX, lastX, n);
    rows = reshape(y, 8, []);
    lines = sprintf('%.6f %d %d %d %d %d %d %d %d\n', [x(1:8:end); rows]);
    text = sprintf(['##TITLE= made up\n##JCAMP-DX= 5.01\n##DATA TYPE= %s\n' ...
        '##.OBSERVE FREQUENCY= %g\n##.OBSERVE NUCLEUS= %s\n##XUNITS= %s\n' ...
        '##FIRSTX= %g\n##LASTX= %g\n##NPOINTS= %d\n##XFACTOR= 1\n##YFACTOR= 1\n' ...
        '##XYDATA= (X++(Y..Y))\n%s##END=\n'], ...
        dataType, bf, nucleus, units, firstX, lastX, n, lines);
end
