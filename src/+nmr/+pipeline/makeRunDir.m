function runDir = makeRunDir(varargin)
% nmr.pipeline.makeRunDir  Create a timestamped run directory under result/runs/
%
% Usage:
%   runDir = nmr.pipeline.makeRunDir()
%     Creates result/runs/<YYYYMMDD_HHMMSS>/ and returns the path.
%
%   runDir = nmr.pipeline.makeRunDir('Prefix', 'batch')
%     Creates result/runs/<YYYYMMDD_HHMMSS>_batch/ (optional label suffix).
%
%   runDir = nmr.pipeline.makeRunDir('BaseDir', '/path/to/result')
%     Override default base directory (default: result/runs/).
%
% Output:
%   runDir - Path of the newly created directory (absolute unless a relative
%            BaseDir is given).
%
% Every execution creates exactly one new folder under
%   result/runs/<YYYYMMDD_HHMMSS>/  and all artifacts are stored there.
%
% See also: nmr.pipeline.runReproduction

    p = inputParser;
    addParameter(p, 'Prefix', '',  @ischar);
    addParameter(p, 'BaseDir', '', @ischar);
    parse(p, varargin{:});

    prefix  = p.Results.Prefix;
    baseDir = p.Results.BaseDir;

    % --- Resolve base directory ---
    if isempty(baseDir)
        % Walk up from this file location to the project root
        thisDir = fileparts(mfilename('fullpath'));  % +pipeline/
        srcDir  = fileparts(thisDir);               % +nmr/
        srcRoot = fileparts(srcDir);                % src/
        projRoot = fileparts(srcRoot);              % project root
        baseDir = fullfile(projRoot, 'result', 'runs');
    end

    % --- Build timestamp string ---
    ts = datestr(now, 'yyyymmdd_HHMMSS');   %#ok<TNOW1,DATST>

    % --- Build directory name ---
    if ~isempty(prefix)
        dirName = [ts, '_', prefix];
    else
        dirName = ts;
    end

    runDir = fullfile(baseDir, dirName);

    % --- Create directory ---
    if ~exist(runDir, 'dir')
        [ok, msg] = mkdir(runDir);
        if ~ok
            error('nmr:pipeline:makeRunDir:mkdirFailed', ...
                'Failed to create run directory: %s (%s)', runDir, msg);
        end
    end

    nmr.util.log.info('Run directory: %s', runDir);
end
