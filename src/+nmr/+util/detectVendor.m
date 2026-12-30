function vendor = detectVendor(dataPath)
% nmr.util.detectVendor - Auto-detect NMR vendor from file/folder structure
%
% Usage:
%   vendor = nmr.util.detectVendor('path/to/data');
%
% Returns:
%   vendor - 'Varian', 'Bruker', 'JEOL', 'JCAMP-DX', 'nmrML', or '' (unknown)
%
% Detection rules (checked in order):
%   JEOL     : path is a file ending with .jdf
%   JCAMP-DX : path is a file ending with .jdx, .dx or .jcamp
%   nmrML    : path is a file ending with .nmrML
%   Varian   : folder contains 'fid' + 'procpar' (with or without .fid name)
%   Bruker   : folder contains 'acqus' (with or without 'fid')
%
% See also: nmr.io.loadBruker, nmr.io.loadVarian, nmr.io.loadJeol

    dataPath = char(dataPath);
    vendor = '';

    if isfile(dataPath)
        % File path: check extension
        [~, ~, ext] = fileparts(dataPath);
        if strcmpi(ext, '.jdf')
            vendor = 'JEOL';
        elseif strcmpi(ext, '.jdx') || strcmpi(ext, '.dx') || strcmpi(ext, '.jcamp')
            vendor = 'JCAMP-DX';
        elseif strcmpi(ext, '.nmrML')
            vendor = 'nmrML';
        end
        return;
    end

    if ~isfolder(dataPath)
        return;
    end

    % Varian: folder ends with .fid and contains both 'fid' binary and 'procpar'
    [~, folderName, folderExt] = fileparts(dataPath);
    if strcmpi(folderExt, '.fid') || strcmpi([folderName folderExt], '.fid')
        if isfile(fullfile(dataPath, 'fid')) && isfile(fullfile(dataPath, 'procpar'))
            vendor = 'Varian';
            return;
        end
    end

    % Also catch Varian even without .fid extension if it has both files
    if isfile(fullfile(dataPath, 'fid')) && isfile(fullfile(dataPath, 'procpar'))
        vendor = 'Varian';
        return;
    end

    % Bruker: folder contains 'acqus'
    if isfile(fullfile(dataPath, 'acqus'))
        vendor = 'Bruker';
        return;
    end

    % Check one level up in case user passed the sample root (Bruker):
    % If any immediate subfolder contains 'acqus', it's likely a Bruker sample root.
    % Return '' to avoid ambiguity -- user should pass experiment dir directly.
end
