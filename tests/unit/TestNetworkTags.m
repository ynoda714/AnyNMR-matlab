classdef TestNetworkTags < matlab.unittest.TestCase
% TestNetworkTags - A unit test that uses the network carries the Network tag.
%
%   tools/run_checks.m leaves tagged tests out, so the checks run offline.
%   The tag is looked for in the file as a whole, not per method.

    properties (Constant)
        ROOT = fileparts(fileparts(fileparts(mfilename('fullpath'))))
        % Built from parts so that this file does not match itself.
        CALL = "\<(web" + "read|web" + "write|web" + "save|url" + "read|url" + "write|" ...
            + "git" + "clone|send" + "mail|tcp" + "client|ftp|sftp|matlab\.net\.http)\>[\.\w]*\("
    end

    methods (Test)
        function networkTestsAreTagged(testCase)
            found = dir(fullfile(testCase.ROOT, 'tests', 'unit', '**', '*.m'));
            testCase.assertNotEmpty(found);
            for f = found'
                code = string(fileread(fullfile(f.folder, f.name)));
                if usesNetwork(code, testCase.CALL)
                    testCase.verifySubstring(code, "'Network'", f.name);
                end
            end
        end

        function detectionFindsACall(testCase)
            testCase.verifyTrue(usesNetwork("x = web" + "read(address);", testCase.CALL));
            testCase.verifyFalse(usesNetwork("% web" + "read(address)", testCase.CALL));
        end
    end
end

function tf = usesNetwork(code, pattern)
    code = regexprep(code, "%[^\n]*", "");
    tf = ~isempty(regexp(code, pattern, "once"));
end
