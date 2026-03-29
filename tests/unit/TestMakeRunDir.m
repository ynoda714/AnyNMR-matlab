classdef TestMakeRunDir < matlab.unittest.TestCase
% TestMakeRunDir  nmr.pipeline.makeRunDir の単体テスト
%
% 実行方法:
%   addpath(genpath('src'));
%   results = runtests('tests/unit/TestMakeRunDir.m');
%   disp(results);
%
% 注意: 作成されたディレクトリは Teardown で削除する。

    properties
        TmpBase    % テスト用一時ベースディレクトリ
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    methods (TestMethodSetup)
        function createTmpBase(testCase)
            testCase.TmpBase = tempname;   % char (makeRunDir は @ischar を要求)
            mkdir(testCase.TmpBase);
            testCase.addTeardown(@() rmdir(testCase.TmpBase, 's'));
        end
    end

    % =========================================================================
    % 基本動作
    % =========================================================================
    methods (Test)

        function testMakeRunDir_createsDirectory(testCase)
            % 指定 BaseDir 配下にディレクトリが実際に作成されること
            runDir = nmr.pipeline.makeRunDir('BaseDir', testCase.TmpBase);
            testCase.verifyTrue(isfolder(runDir), ...
                'makeRunDir が返したパスのディレクトリが存在しない');
        end

        function testMakeRunDir_returnsCharPath(testCase)
            % 返却値が char 型のパス文字列であること
            runDir = nmr.pipeline.makeRunDir('BaseDir', testCase.TmpBase);
            testCase.verifyClass(runDir, 'char');
        end

        function testMakeRunDir_pathIsAbsolute(testCase)
            % 返却パスがフルパス (絶対パス) であること
            runDir = nmr.pipeline.makeRunDir('BaseDir', testCase.TmpBase);
            % Windows: ドライブレター or UNC で始まる
            % Unix:    '/' で始まる
            isAbs = ~isempty(regexp(runDir, '^([A-Za-z]:\\|\\\\|/)', 'once'));
            testCase.verifyTrue(isAbs, '返却パスは絶対パスでなければならない');
        end

        function testMakeRunDir_dirNameContainsDateFormat(testCase)
            % ディレクトリ名が YYYYMMDD_HHMMSS 形式のタイムスタンプを含むこと
            runDir = nmr.pipeline.makeRunDir('BaseDir', testCase.TmpBase);
            [~, dirName] = fileparts(runDir);
            testCase.verifyNotEmpty( ...
                regexp(dirName, '^\d{8}_\d{6}', 'match'), ...
                'ディレクトリ名が YYYYMMDD_HHMMSS 形式で始まっていない');
        end

    end

    % =========================================================================
    % Prefix オプション
    % =========================================================================
    methods (Test)

        function testMakeRunDir_prefixAppendsToName(testCase)
            % Prefix オプションがディレクトリ名に追加されること
            runDir = nmr.pipeline.makeRunDir('BaseDir', testCase.TmpBase, ...
                                             'Prefix', 'mytest');
            [~, dirName] = fileparts(runDir);
            testCase.verifyTrue(endsWith(dirName, '_mytest'), ...
                'Prefix が末尾に付加されていない');
        end

        function testMakeRunDir_noPrefixNoUnderscore(testCase)
            % Prefix 省略時はアンダースコアなしのタイムスタンプのみ
            runDir = nmr.pipeline.makeRunDir('BaseDir', testCase.TmpBase);
            [~, dirName] = fileparts(runDir);
            % 名前の末尾にアンダースコアがないこと
            testCase.verifyEmpty( ...
                regexp(dirName, '_$', 'match'), ...
                'Prefix なし時にアンダースコアが末尾に残っている');
        end

    end

    % =========================================================================
    % BaseDir オプション
    % =========================================================================
    methods (Test)

        function testMakeRunDir_baseDirIsRespected(testCase)
            % BaseDir で指定したパス配下にディレクトリが作られること
            subBase = fullfile(testCase.TmpBase, 'custom_base');
            mkdir(subBase);
            runDir = nmr.pipeline.makeRunDir('BaseDir', subBase);
            testCase.verifyTrue(startsWith(runDir, subBase), ...
                '返却パスが BaseDir で始まっていない');
            testCase.verifyTrue(isfolder(runDir));
        end

    end

end
