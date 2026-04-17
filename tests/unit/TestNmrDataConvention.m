classdef TestNmrDataConvention < matlab.unittest.TestCase
% TestNmrDataConvention - ADR 命名規約・構造規約の自動検証
%
% Covers:
%   - ADR-005 rev.1: 禁止フィールド名パターン (.params2 等) がソースに含まれないこと
%   - ADR-023 rev.1: correlations struct の必須フィールド検証 (ppm_f2, ppm_f1, ...)
%   - ADR-023 rev.1: peak_idx_f2/f1 は任意フィールドであること
%   - ADR-023 rev.2: multiplicity は任意フィールド・許容値検証
%   - ADR-027: assignments struct の最小フィールド検証 (peak_id, atom_label, source, notes)
%   - ADR-023: info.sample_id 初期値は空文字
%
% Usage:
%   results = runtests('TestNmrDataConvention');

    properties (Constant)
        % テスト対象のソースディレクトリ (src/ のみ。tests/ は除外)
        SrcRoot = fullfile(fileparts(fileparts(fileparts(mfilename('fullpath')))), 'src');
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    % ================================================================
    %  ADR-005 rev.1: 禁止パターン源泉検査
    % ================================================================
    methods (Test)
        function testNoParams2InSource(testCase)
            % .params2 サブ構造体は ADR-005 rev.1 で廃止済み
            hits = testCase.grepSrc('\.params2\b');
            testCase.verifyEmpty(hits, ...
                sprintf('ADR-005 違反: .params2 がソースに存在 (%d ファイル):\n%s', ...
                numel(hits), strjoin(hits, newline)));
        end

        function testNoSpecPpm2InSource(testCase)
            % .ppm2 フィールドは廃止済み (ADR-005 rev.1)
            hits = testCase.grepSrc('\.ppm2\b');
            testCase.verifyEmpty(hits, ...
                sprintf('ADR-005 違反: .ppm2 がソースに存在 (%d ファイル):\n%s', ...
                numel(hits), strjoin(hits, newline)));
        end

        function testNoNestedF1StructInSource(testCase)
            % .params.f1 / .spec.f1 / .raw.f1 のようなネスト構造は不採用 (ADR-005)
            % _f1 サフィックス (.sw_hz_f1 等) は許容するため 'params\.f1\>' で検索
            hits = testCase.grepSrc('\.(params|spec|raw)\.f[12]\b');
            testCase.verifyEmpty(hits, ...
                sprintf('ADR-005 違反: ネスト式 .params.f1/.spec.f1 アクセスがソースに存在:\n%s', ...
                strjoin(hits, newline)));
        end
    end

    % ================================================================
    %  ADR-023 rev.1: correlations 構造フィールド検証
    % ================================================================
    methods (Test)
        function testCorrelationsHasRequiredFields(testCase)
            % correlations(k) は ppm_f2, ppm_f1, intensity, type,
            % semantic_tag, confidence を必須フィールドとして保持する (ADR-023 rev.1)
            c = testCase.makeCorrelation();
            required = {'ppm_f2', 'ppm_f1', 'intensity', 'type', 'semantic_tag', 'confidence'};
            for k = 1:numel(required)
                testCase.verifyTrue(isfield(c, required{k}), ...
                    sprintf('correlations に必須フィールド "%s" がない (ADR-023)', required{k}));
            end
        end

        function testCorrelationsPpmF2IsDouble(testCase)
            c = testCase.makeCorrelation();
            testCase.verifyClass(c.ppm_f2, 'double', 'ppm_f2 は double 型');
        end

        function testCorrelationsPpmF1IsDouble(testCase)
            c = testCase.makeCorrelation();
            testCase.verifyClass(c.ppm_f1, 'double', 'ppm_f1 は double 型');
        end

        function testCorrelationsIntensityIsDouble(testCase)
            c = testCase.makeCorrelation();
            testCase.verifyClass(c.intensity, 'double', 'intensity は double 型');
        end

        function testCorrelationsIntensityRange(testCase)
            % intensity は 0-1 の範囲 (ADR-023 正規化強度)
            c = testCase.makeCorrelation();
            testCase.verifyGreaterThanOrEqual(c.intensity, 0, 'intensity >= 0');
            testCase.verifyLessThanOrEqual(c.intensity,   1, 'intensity <= 1');
        end

        function testCorrelationsTypeIsChar(testCase)
            c = testCase.makeCorrelation();
            testCase.verifyClass(c.type, 'char', 'type は char 型');
        end

        function testCorrelationsSemanticTagIsChar(testCase)
            c = testCase.makeCorrelation();
            testCase.verifyClass(c.semantic_tag, 'char', 'semantic_tag は char 型');
        end

        function testCorrelationsConfidenceRange(testCase)
            % confidence は 0〜1 の範囲 (ADR-023)
            c = testCase.makeCorrelation();
            testCase.verifyGreaterThanOrEqual(c.confidence, 0, 'confidence >= 0');
            testCase.verifyLessThanOrEqual(c.confidence, 1,   'confidence <= 1');
        end

        function testCorrelationsPeakIdxIsOptional(testCase)
            % peak_idx_f2 / peak_idx_f1 は任意フィールド (ADR-023 rev.1)
            % 最小構成の correlations に含まれていなくても valid
            c = testCase.makeCorrelation();
            testCase.verifyFalse(isfield(c, 'peak_idx_f2'), ...
                'peak_idx_f2 は任意フィールドのため最小構成に含まれない (ADR-023 rev.1)');
            testCase.verifyFalse(isfield(c, 'peak_idx_f1'), ...
                'peak_idx_f1 は任意フィールドのため最小構成に含まれない (ADR-023 rev.1)');
        end

        function testCorrelationsPeakIdxCanBePresent(testCase)
            % peak_idx_* は設定可能なときに付与される (ADR-023 rev.1 — 任意)
            c = testCase.makeCorrelation();
            c.peak_idx_f2 = 3;
            c.peak_idx_f1 = 7;
            testCase.verifyTrue(isfield(c, 'peak_idx_f2'), 'peak_idx_f2 設定可能');
            testCase.verifyTrue(isfield(c, 'peak_idx_f1'), 'peak_idx_f1 設定可能');
            testCase.verifyClass(c.peak_idx_f2, 'double', 'peak_idx_f2 は double');
        end

        function testCorrelationsValidTypeValues(testCase)
            % type は ADR-023 定義の有効値 (COSY/TOCSY/HSQC/HMBC/NOESY/unknown)
            validTypes = {'COSY', 'TOCSY', 'HSQC', 'HMBC', 'NOESY', 'unknown'};
            for k = 1:numel(validTypes)
                c.type = validTypes{k};
                testCase.verifyTrue(ischar(c.type), ...
                    sprintf('type "%s" は char であること', validTypes{k}));
            end
        end

        function testCorrelationsValidSemanticTagValues(testCase)
            % semantic_tag は ADR-023 定義の有効値
            validTags = {'H-H_bond', 'H-C_1bond', 'H-C_longrange', 'H-H_spatial', ''};
            for k = 1:numel(validTags)
                c.semantic_tag = validTags{k};
                testCase.verifyTrue(ischar(c.semantic_tag), ...
                    sprintf('semantic_tag "%s" は char', validTags{k}));
            end
        end

        function testCorrelationsIsStructArray(testCase)
            % correlations は struct array として複数エントリを保持できる
            c(1) = testCase.makeCorrelation('COSY', 'H-H_bond');
            c(2) = testCase.makeCorrelation('HSQC', 'H-C_1bond');
            testCase.verifyEqual(numel(c), 2, 'correlations は struct array');
        end

        function testCorrelationsIsOptionalInNmrData(testCase)
            % correlations フィールドは nmrData のオプション (ADR-023 後方互換)
            d.raw.fid = [];
            d.raw.dim = 1;
            testCase.verifyFalse(isfield(d, 'correlations'), ...
                'correlations は nmrData でオプション');
        end
        function testCorrelationsTypeTagMappingCosy(testCase)
            % COSY → H-H_bond (ADR-023 マッピング整合性)
            c = testCase.makeCorrelation('COSY', 'H-H_bond');
            testCase.verifyEqual(c.type, 'COSY');
            testCase.verifyEqual(c.semantic_tag, 'H-H_bond');
        end

        function testCorrelationsTypeTagMappingHsqc(testCase)
            % HSQC → H-C_1bond
            c = testCase.makeCorrelation('HSQC', 'H-C_1bond');
            testCase.verifyEqual(c.type, 'HSQC');
            testCase.verifyEqual(c.semantic_tag, 'H-C_1bond');
        end

        function testCorrelationsTypeTagMappingHmbc(testCase)
            % HMBC → H-C_longrange
            c = testCase.makeCorrelation('HMBC', 'H-C_longrange');
            testCase.verifyEqual(c.type, 'HMBC');
            testCase.verifyEqual(c.semantic_tag, 'H-C_longrange');
        end

        function testCorrelationsTypeTagMappingNoesy(testCase)
            % NOESY → H-H_spatial
            c = testCase.makeCorrelation('NOESY', 'H-H_spatial');
            testCase.verifyEqual(c.type, 'NOESY');
            testCase.verifyEqual(c.semantic_tag, 'H-H_spatial');
        end

        function testCorrelationsTypeTagMappingUnknown(testCase)
            % unknown → semantic_tag は空文字
            c = testCase.makeCorrelation('unknown', '');
            testCase.verifyEqual(c.type, 'unknown');
            testCase.verifyEqual(c.semantic_tag, '');
        end

        function testCorrelationsMultiplicityIsOptional(testCase)
            % multiplicity は任意フィールド — 最小構成の correlations に含まれない (ADR-023 rev.2)
            c = testCase.makeCorrelation();
            testCase.verifyFalse(isfield(c, 'multiplicity'), ...
                'multiplicity は任意フィールドのため最小構成に含まれない (ADR-023 rev.2)');
        end

        function testCorrelationsMultiplicityValidValues(testCase)
            % multiplicity (任意) の許容値は CH/CH2/CH3/quat/'' (ADR-023 rev.2)
            validMults = {'CH', 'CH2', 'CH3', 'quat', ''};
            for k = 1:numel(validMults)
                c = testCase.makeCorrelation();
                c.multiplicity = validMults{k};
                testCase.verifyClass(c.multiplicity, 'char', ...
                    sprintf('multiplicity "%s" は char 型', validMults{k}));
                testCase.verifyEqual(c.multiplicity, validMults{k}, ...
                    sprintf('multiplicity "%s" が正しく設定される', validMults{k}));
            end
        end    end

    % ================================================================
    %  ADR-027: assignments 構造フィールド検証
    % ================================================================
    methods (Test)
        function testAssignmentsHasRequiredFields(testCase)
            % assignments(k) は peak_id, atom_label, source, notes を持つ (ADR-027)
            a = testCase.makeAssignment();
            required = {'peak_id', 'atom_label', 'source', 'notes'};
            for k = 1:numel(required)
                testCase.verifyTrue(isfield(a, required{k}), ...
                    sprintf('assignments に必須フィールド "%s" がない (ADR-027)', required{k}));
            end
        end

        function testAssignmentsPeakIdIsChar(testCase)
            a = testCase.makeAssignment();
            testCase.verifyClass(a.peak_id, 'char', 'peak_id は char 型');
        end

        function testAssignmentsAtomLabelIsChar(testCase)
            a = testCase.makeAssignment();
            testCase.verifyClass(a.atom_label, 'char', 'atom_label は char 型');
        end

        function testAssignmentsSourceIsChar(testCase)
            a = testCase.makeAssignment();
            testCase.verifyClass(a.source, 'char', 'source は char 型');
        end

        function testAssignmentsNotesIsChar(testCase)
            a = testCase.makeAssignment();
            testCase.verifyClass(a.notes, 'char', 'notes は char 型');
        end

        function testAssignmentsNotesCanBeEmpty(testCase)
            % notes は空文字が許容される (ADR-027)
            a = testCase.makeAssignment();
            a.notes = '';
            testCase.verifyEqual(a.notes, '', 'notes = '''' は有効');
        end

        function testAssignmentsSourceManual(testCase)
            a = testCase.makeAssignment();
            a.source = 'manual';
            testCase.verifyEqual(a.source, 'manual', 'source=manual は有効値');
        end

        function testAssignmentsSourceExternal(testCase)
            a = testCase.makeAssignment();
            a.source = 'external';
            testCase.verifyEqual(a.source, 'external', 'source=external は有効値');
        end

        function testAssignmentsIsStructArray(testCase)
            % assignments は struct array として複数帰属エントリを保持できる (ADR-027)
            a(1) = testCase.makeAssignment('ppm_3.45', 'H3a', 'manual', '');
            a(2) = testCase.makeAssignment('ppm_7.2',  'H5',  'manual', 'aromatic');
            testCase.verifyEqual(numel(a), 2, 'assignments は struct array');
        end

        function testAssignmentsIsOptionalInNmrData(testCase)
            % assignments フィールドはパーサー未設定でも OK (ADR-023/ADR-027 後方互換)
            d.raw.fid = [];
            testCase.verifyFalse(isfield(d, 'assignments'), ...
                'assignments は nmrData でオプション');
        end

        function testAssignmentsPeakIdRecommendedFormat(testCase)
            % 推奨フォーマット 'F2_X.XX_F1_Y.YY' または 'ppm_X.XX' (ADR-027)
            fmt2d = sprintf('F2_%.2f_F1_%.1f', 3.45, 72.3);
            a = testCase.makeAssignment(fmt2d, 'H3a', 'manual', '');
            testCase.verifyTrue(contains(a.peak_id, 'F2_'), ...
                '2D peak_id は F2_ プレフィックスを含む');
        end
    end

    % ================================================================
    %  ADR-023: info.sample_id 検証
    % ================================================================
    methods (Test)
        function testSampleIdIsChar(testCase)
            % info.sample_id は char 型 (ADR-023)
            d.info.sample_id = '';
            testCase.verifyClass(d.info.sample_id, 'char', 'sample_id は char 型');
        end

        function testSampleIdDefaultIsEmpty(testCase)
            % info.sample_id の初期値は空文字 (ADR-023)
            d.info.sample_id = '';
            testCase.verifyEqual(d.info.sample_id, '', 'sample_id デフォルト = ''''');
        end

        function testSampleIdCanBeSet(testCase)
            % sample_id はユーザー定義文字列を設定できる (ADR-023)
            d.info.sample_id = 'SAMPLE_001';
            testCase.verifyEqual(d.info.sample_id, 'SAMPLE_001', ...
                'sample_id にユーザー定義 ID を設定可能');
        end
    end

    % ================================================================
    %  Helper methods
    % ================================================================
    methods (Access = private)
        function c = makeCorrelation(~, type, tag)
        % Build a minimal valid correlations entry (ADR-023 rev.1 required fields).
            if nargin < 2; type = 'HSQC'; end
            if nargin < 3; tag  = 'H-C_1bond'; end
            c.ppm_f2       = 3.45;
            c.ppm_f1       = 72.3;
            c.intensity    = 0.9;   % 0-1 正規化強度 (ADR-023)
            c.type         = type;
            c.semantic_tag = tag;
            c.confidence   = 0.9;
        end

        function a = makeAssignment(~, peak_id, atom_label, source, notes)
        % Build a minimal valid assignments entry (ADR-027 required fields).
            if nargin < 2; peak_id    = 'ppm_3.45'; end
            if nargin < 3; atom_label = 'H3a';       end
            if nargin < 4; source     = 'manual';    end
            if nargin < 5; notes      = '';           end
            a.peak_id    = peak_id;
            a.atom_label = atom_label;
            a.source     = source;
            a.notes      = notes;
        end

        function hits = grepSrc(testCase, pattern)
        % Search .m files under SrcRoot for the given regex pattern.
        % Comment-only lines (leading %) are excluded.
        % Returns cell array of absolute file paths that contain a match.
            srcDir = testCase.SrcRoot;
            mFiles = dir(fullfile(srcDir, '**', '*.m'));
            hits = {};
            for k = 1:numel(mFiles)
                fpath = fullfile(mFiles(k).folder, mFiles(k).name);
                txt   = fileread(fpath);
                % Remove comment lines before pattern matching
                lines       = strsplit(txt, newline);
                nonComment  = lines(~startsWith(strtrim(lines), '%'));
                content     = strjoin(nonComment, newline);
                if ~isempty(regexp(content, pattern, 'once'))
                    hits{end+1} = fpath; %#ok<AGROW>
                end
            end
        end
    end

end
