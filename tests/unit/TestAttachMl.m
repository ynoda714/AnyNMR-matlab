classdef TestAttachMl < matlab.unittest.TestCase
% TestAttachMl — Unit tests for nmr.ml.attachMl (ADR-020)
%
% 実行方法:
%   addpath(genpath('src'));
%   results = runtests('tests/unit/TestAttachMl.m');
%   disp(results);

    methods (TestClassSetup)
        function setupPaths(~) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    % =========================================================================
    % label フィールド
    % =========================================================================
    methods (Test)

        function testAttachLabel_char(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('label', 'GroupA'));
            tc.verifyEqual(char(d.ml.label), 'GroupA');
        end

        function testAttachLabel_string(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('label', "GroupB"));
            tc.verifyEqual(char(d.ml.label), 'GroupB');
        end

        function testAttachLabel_categorical(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('label', categorical({'ClassC'})));
            tc.verifyEqual(char(d.ml.label), 'ClassC');
        end

        function testAttachLabel_overwrite(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('label', 'First'));
            d = nmr.ml.attachMl(d, struct('label', 'Second'));
            tc.verifyEqual(char(d.ml.label), 'Second');
        end

        function testError_invalidLabel_numeric(tc)
            d = tc.makeMinimalNmrData();
            tc.verifyError(@() nmr.ml.attachMl(d, struct('label', 123)), ...
                           'nmr:ml:attachMl:invalidLabel');
        end

        function testError_invalidLabel_struct(tc)
            d = tc.makeMinimalNmrData();
            tc.verifyError(@() nmr.ml.attachMl(d, struct('label', struct())), ...
                           'nmr:ml:attachMl:invalidLabel');
        end

    end

    % =========================================================================
    % features フィールド
    % =========================================================================
    methods (Test)

        function testAttachFeatures_binning(tc)
            d = tc.makeMinimalNmrData();
            feat.row     = [1.0, 2.0, 3.0];
            feat.ppm     = [8.0, 7.0, 6.0];
            feat.method  = 'binning';
            feat.options = struct('BinWidth', 0.01);
            d = nmr.ml.attachMl(d, struct('features', feat));
            tc.verifyTrue(isfield(d.ml, 'features'));
            tc.verifyEqual(d.ml.features.row, [1.0, 2.0, 3.0]);
            tc.verifyEqual(d.ml.features.method, 'binning');
        end

        function testAttachFeatures_interpolation(tc)
            d = tc.makeMinimalNmrData();
            feat.row     = zeros(1, 64);
            feat.ppm     = linspace(10, 0, 64);
            feat.method  = 'interpolation';
            feat.options = struct('NPts', 64);
            d = nmr.ml.attachMl(d, struct('features', feat));
            tc.verifyEqual(d.ml.features.method, 'interpolation');
        end

        function testError_invalidFeatures_notStruct(tc)
            d = tc.makeMinimalNmrData();
            tc.verifyError(@() nmr.ml.attachMl(d, struct('features', 'notStruct')), ...
                           'nmr:ml:attachMl:invalidFeatures');
        end

    end

    % =========================================================================
    % pca_score フィールド
    % =========================================================================
    methods (Test)

        function testAttachPcaScore_rowVector(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('pca_score', [0.5, -0.3]));
            tc.verifyEqual(d.ml.pca_score, [0.5, -0.3]);
        end

        function testAttachPcaScore_colVectorNormalized(tc)
            % 列ベクトルは行ベクトルに変換される
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('pca_score', [1.0; 2.0; 3.0]));
            tc.verifySize(d.ml.pca_score, [1, 3]);
            tc.verifyEqual(d.ml.pca_score, [1.0, 2.0, 3.0]);
        end

        function testAttachPcaScore_scalar(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('pca_score', 1.5));
            tc.verifyEqual(d.ml.pca_score, 1.5);
        end

        function testError_invalidPcaScore_char(tc)
            d = tc.makeMinimalNmrData();
            tc.verifyError(@() nmr.ml.attachMl(d, struct('pca_score', 'bad')), ...
                           'nmr:ml:attachMl:invalidPcaScore');
        end

    end

    % =========================================================================
    % plsda_score フィールド
    % =========================================================================
    methods (Test)

        function testAttachPlsdaScore_rowVector(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('plsda_score', [1.2, -0.4, 0.8]));
            tc.verifyEqual(d.ml.plsda_score, [1.2, -0.4, 0.8]);
        end

        function testAttachPlsdaScore_colVectorNormalized(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('plsda_score', [-0.5; 1.2]));
            tc.verifySize(d.ml.plsda_score, [1, 2]);
            tc.verifyEqual(d.ml.plsda_score, [-0.5, 1.2]);
        end

        function testError_invalidPlsdaScore_struct(tc)
            d = tc.makeMinimalNmrData();
            tc.verifyError(@() nmr.ml.attachMl(d, struct('plsda_score', struct())), ...
                           'nmr:ml:attachMl:invalidPlsdaScore');
        end

    end

    % =========================================================================
    % pred_class フィールド
    % =========================================================================
    methods (Test)

        function testAttachPredClass_char(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('pred_class', 'ClassA'));
            tc.verifyEqual(char(d.ml.pred_class), 'ClassA');
        end

        function testAttachPredClass_string(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('pred_class', "ClassB"));
            tc.verifyEqual(char(d.ml.pred_class), 'ClassB');
        end

        function testAttachPredClass_categorical(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('pred_class', categorical({'ClassC'})));
            tc.verifyEqual(char(d.ml.pred_class), 'ClassC');
        end

        function testError_invalidPredClass_numeric(tc)
            d = tc.makeMinimalNmrData();
            tc.verifyError(@() nmr.ml.attachMl(d, struct('pred_class', 99)), ...
                           'nmr:ml:attachMl:invalidPredClass');
        end

    end

    % =========================================================================
    % timestamp テスト
    % =========================================================================
    methods (Test)

        function testTimestampIsSet(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('label', 'X'));
            tc.verifyTrue(isfield(d.ml, 'timestamp'));
            tc.verifyFalse(isempty(d.ml.timestamp));
        end

        function testTimestampIsChar(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('label', 'X'));
            tc.verifyClass(d.ml.timestamp, 'char');
        end

        function testTimestampFormat(tc)
            % 'yyyy-mm-dd HH:MM:SS' 形式 (19 文字) であること
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('label', 'X'));
            tc.verifyEqual(numel(d.ml.timestamp), 19);
        end

    end

    % =========================================================================
    % 複合・非破壊テスト
    % =========================================================================
    methods (Test)

        function testMultipleFields_setTogether(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('label', 'A', 'pca_score', [1.0, 2.0]));
            tc.verifyEqual(char(d.ml.label), 'A');
            tc.verifyEqual(d.ml.pca_score, [1.0, 2.0]);
        end

        function testMerge_preservesExistingFields(tc)
            % 2 回呼び出し: 最初に label、次に pca_score → 両方残る
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('label', 'A'));
            d = nmr.ml.attachMl(d, struct('pca_score', [0.1, 0.2]));
            tc.verifyTrue(isfield(d.ml, 'label'));
            tc.verifyEqual(char(d.ml.label), 'A');
            tc.verifyEqual(d.ml.pca_score, [0.1, 0.2]);
        end

        function testDoesNotModifyParams(tc)
            d = tc.makeMinimalNmrData();
            origBf = d.params.bf;
            d = nmr.ml.attachMl(d, struct('label', 'A'));
            tc.verifyEqual(d.params.bf, origBf);
        end

        function testDoesNotModifyProc(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct('label', 'A'));
            tc.verifyFalse(d.proc.isFT);
        end

        function testEmptyMlData_onlyTimestampSet(tc)
            d = tc.makeMinimalNmrData();
            d = nmr.ml.attachMl(d, struct());
            tc.verifyTrue(isfield(d.ml, 'timestamp'));
            tc.verifyFalse(isfield(d.ml, 'label'));
        end

    end

    % =========================================================================
    % S-11 Phase 3: ループパターン検証
    % =========================================================================
    methods (Test)

        function testLoopPattern_multipleScores_persisted(tc)
            % S-11 Phase 2 で使用したパターンの模擬:
            %   for k = 1:N
            %     nd = nmrDataArray(k);
            %     nd = nmr.ml.attachMl(nd, struct('pca_score', score(k,:)));
            %     nmrDataArray(k).ml = nd.ml;
            %   end
            % スカラー変数経由で設定した ml フィールドが配列に正しく反映されることを確認する
            n = 3;
            scores = [1.1, -0.5; 2.2, 0.3; -0.7, 1.8];  % 3×2 スコア行列
            nmrArr = repmat(tc.makeMinimalNmrData(), 1, n);
            for k = 1:n
                nd = nmrArr(k);
                nd = nmr.ml.attachMl(nd, struct('pca_score', scores(k,:)));
                nmrArr(k).ml = nd.ml;
            end
            for k = 1:n
                tc.verifyTrue(isfield(nmrArr(k).ml, 'pca_score'), ...
                    sprintf('サンプル %d の ml.pca_score が設定されていません', k));
                tc.verifyEqual(nmrArr(k).ml.pca_score, scores(k,:), 'AbsTol', 1e-12, ...
                    sprintf('サンプル %d の pca_score 値が一致しません', k));
            end
        end

    end

    % =========================================================================
    % エラーテスト
    % =========================================================================
    methods (Test)

        function testError_invalidNmrData_char(tc)
            tc.verifyError(@() nmr.ml.attachMl('notStruct', struct()), ...
                           'nmr:ml:attachMl:invalidInput');
        end

        function testError_invalidNmrData_numeric(tc)
            tc.verifyError(@() nmr.ml.attachMl(42, struct()), ...
                           'nmr:ml:attachMl:invalidInput');
        end

        function testError_invalidMlData_char(tc)
            d = tc.makeMinimalNmrData();
            tc.verifyError(@() nmr.ml.attachMl(d, 'notStruct'), ...
                           'nmr:ml:attachMl:invalidMlData');
        end

        function testError_invalidMlData_numeric(tc)
            d = tc.makeMinimalNmrData();
            tc.verifyError(@() nmr.ml.attachMl(d, [1, 2, 3]), ...
                           'nmr:ml:attachMl:invalidMlData');
        end

    end

    % =========================================================================
    % ヘルパー
    % =========================================================================
    methods (Access = private)
        function d = makeMinimalNmrData(~)
            d.raw.fid          = complex(randn(64, 1), randn(64, 1));
            d.raw.dim          = 1;
            d.raw.time         = linspace(0, 1, 64)';
            d.params.bf        = 400.13;
            d.params.sw_hz     = 8000;
            d.params.npts      = 64;
            d.params.nucleus   = '1H';
            d.params.ref_ppm   = 0;
            d.proc.isFT        = false;
            d.proc.isPhased    = false;
            d.info.vendor      = 'Varian';
            d.info.source_path = '/test/path.fid';
        end
    end

end
