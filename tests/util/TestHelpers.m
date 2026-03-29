classdef TestHelpers
% TestHelpers - 共通テストヘルパー（静的メソッド集）
%
% 単一ローレンツピークを持つ合成 nmrData を手軽に生成する。
% E-2 / E-3 など、同パターンの合成データが必要なテストで再利用する。
%
% 使い方:
%   d = TestHelpers.makeSyntheticSpectrum();
%   d = TestHelpers.makeSyntheticSpectrum('bf', 600, 'sw', 6000, 'N', 2048);
%   d = TestHelpers.makeSyntheticSpectrum('doFFT', true);
%   d = TestHelpers.makeSyntheticSpectrum('doFFT', true, 'freq_hz', [100 300], 'T2', [0.1 0.05]);
%
% オプション (Name-Value):
%   'bf'       (default 400)      基本周波数 (MHz)
%   'sw'       (default 4000)     スイープ幅 (Hz)
%   'N'        (default 1024)     FID 複素点数
%   'freq_hz'  (default 200)      ピーク周波数オフセット (Hz)。配列可 (複数ピーク)
%   'T2'       (default 0.1)      T2 緩和時定数 (s)。配列可 (ピーク毎)
%   'amplitude' (default 1)       ピーク振幅。配列可 (ピーク毎)
%   'nucleus'  (default '1H')     核種文字列
%   'doFFT'    (default false)    true の場合 doFFT して isFT=true 状態で返す
%
% 返り値:
%   nmrData - 有効な nmrData 構造体 (単体テスト用 minimal 構成)
%   E-1a 規約: spec.ppm / spec.hz は列ベクトル (doFFT=true 時)

    methods (Static)
        function nmrData = makeSyntheticSpectrum(varargin)
        % 単一（または複数）ローレンツピーク合成スペクトルの nmrData を返す。

            p = inputParser;
            addParameter(p, 'bf',      400,   @(x) isnumeric(x) && isscalar(x) && x > 0);
            addParameter(p, 'sw',      4000,  @(x) isnumeric(x) && isscalar(x) && x > 0);
            addParameter(p, 'N',       1024,  @(x) isnumeric(x) && isscalar(x) && x > 0);
            addParameter(p, 'freq_hz', 200,   @(x) isnumeric(x));
            addParameter(p, 'T2',      0.1,   @(x) isnumeric(x));
            addParameter(p, 'amplitude', 1,   @(x) isnumeric(x));
            addParameter(p, 'nucleus', '1H',  @(x) ischar(x) || isstring(x));
            addParameter(p, 'doFFT',   false, @(x) islogical(x) || isnumeric(x));
            parse(p, varargin{:});
            opts = p.Results;

            bf      = opts.bf;
            sw      = opts.sw;
            N       = opts.N;
            freqs   = opts.freq_hz(:);
            t2s     = opts.T2(:);
            amps    = opts.amplitude(:);
            nucleus = char(opts.nucleus);

            % T2 配列をピーク数に合わせてブロードキャスト
            if numel(t2s) == 1 && numel(freqs) > 1
                t2s = repmat(t2s, numel(freqs), 1);
            end
            if numel(amps) == 1 && numel(freqs) > 1
                amps = repmat(amps, numel(freqs), 1);
            end

            dt = 1 / sw;
            t  = (0 : N-1)' * dt;   % 列ベクトル

            % 複数ローレンツ FID の重ね合わせ
            fid = zeros(N, 1);
            for k = 1:numel(freqs)
                fid = fid + amps(k) .* exp(2*pi*1i * freqs(k) .* t) .* exp(-t ./ t2s(k));
            end

            nmrData = struct();
            nmrData.raw.fid        = fid;
            nmrData.raw.dim        = 1;
            nmrData.raw.time       = t;
            nmrData.spec.data      = [];
            nmrData.spec.ppm       = [];
            nmrData.spec.hz        = [];
            nmrData.params.bf      = bf;
            nmrData.params.sw_hz   = sw;
            nmrData.params.npts    = N;
            nmrData.params.nucleus = nucleus;
            nmrData.params.ref_ppm = 0;
            nmrData.params.grpdly  = 0;
            nmrData.proc.isFT      = false;
            nmrData.proc.isPhased  = false;
            nmrData.proc.ph0       = 0;
            nmrData.proc.ph1       = 0;
            nmrData.info.vendor      = 'Synthetic';
            nmrData.info.source_path = 'synthetic';
            nmrData.info.orig_header = struct();

            if opts.doFFT
                addpath(genpath(fullfile(fileparts(fileparts(fileparts( ...
                    mfilename('fullpath')))), 'src')));
                nmrData = nmr.processing.doFFT(nmrData, 'firstPointCorr', false);
            end
        end
    end
end
