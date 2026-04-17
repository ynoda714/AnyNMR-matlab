function cfg = loadConfig(configPath)
% loadConfig - Load NMR processing configuration from JSON
%
% Usage:
%   cfg = loadConfig();                          % auto-detect config/settings.json
%   cfg = loadConfig('path/to/settings.json');   % explicit path
%
% Priority: environment variables > settings.json > defaults
%
% See also: nmr.pipeline.makeRunDir

    if nargin < 1
        projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
        configPath = fullfile(projectRoot, 'config', 'settings.json');
    end

    % Start with defaults
    cfg = defaultConfig();

    % Merge file config if it exists
    if isfile(configPath)
        fileCfg = jsondecode(fileread(configPath));
        cfg = mergeStructs(cfg, fileCfg);
        nmr.util.log.info('Config loaded: %s', configPath);
    else
        nmr.util.log.warn('Config not found, using defaults: %s', configPath);
    end

    % Environment variable overrides (NMR_<SECTION>_<KEY>)
    cfg = applyEnvOverrides(cfg);
end

%% --- Local functions ---

function cfg = defaultConfig()
    cfg.runtime.eval_mode       = 'prod';
    cfg.input.data_path         = '';
    cfg.input.vendor            = 'auto';
    cfg.processing.window_function     = 'exponential';
    cfg.processing.line_broadening     = 0.3;
    cfg.processing.gaussian_broadening = 0.1;
    cfg.processing.matched_t2star      = 0.08;
    cfg.processing.matched_lb_scale    = 1.0;
    cfg.processing.matched_lb_auto     = false;
    cfg.processing.matched_lb_candidates = [0.5 0.75 1.0 1.25 1.5 2.0];
    cfg.processing.matched_snr_noise_frac = 0.05;
    cfg.processing.matched_opt_objective = 'snr_lw';
    cfg.processing.matched_lw_penalty_weight = 0.5;
    cfg.processing.matched_lw_ref_hz = 3.0;
    cfg.processing.matched_stat        = 'median';
    cfg.processing.zero_fill_factor    = 2;
    cfg.processing.auto_phase          = false;
    cfg.processing.baseline_correction = 'none';
    cfg.processing.baseline_order      = 5;
    cfg.visualization.ppm_range   = [];
    cfg.visualization.normalize   = true;
    cfg.output.root_dir    = 'result/intermediate';
    cfg.output.save_mat    = true;
    cfg.output.save_png    = true;
    cfg.output.export_csv  = false;
    cfg.run.root_dir       = 'result/runs';
    cfg.run.publish_latest = true;
end

function out = mergeStructs(base, override)
    out = base;
    fields = fieldnames(override);
    for i = 1:numel(fields)
        f = fields{i};
        if isstruct(override.(f)) && isfield(base, f) && isstruct(base.(f))
            out.(f) = mergeStructs(base.(f), override.(f));
        else
            out.(f) = override.(f);
        end
    end
end

function cfg = applyEnvOverrides(cfg)
    sections = fieldnames(cfg);
    for s = 1:numel(sections)
        sec = sections{s};
        if ~isstruct(cfg.(sec)); continue; end
        keys = fieldnames(cfg.(sec));
        for k = 1:numel(keys)
            key = keys{k};
            envName = upper(sprintf('NMR_%s_%s', sec, key));
            val = getenv(envName);
            if ~isempty(val)
                orig = cfg.(sec).(key);
                if islogical(orig)
                    cfg.(sec).(key) = strcmpi(val, 'true') || strcmp(val, '1');
                elseif isnumeric(orig)
                    cfg.(sec).(key) = str2double(val);
                else
                    cfg.(sec).(key) = val;
                end
                nmr.util.log.info('Env override: %s = %s', envName, val);
            end
        end
    end
end
