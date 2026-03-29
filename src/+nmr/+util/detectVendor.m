function vendor = detectVendor(dataPath)
% nmr.util.detectVendor - Auto-detect NMR vendor from file/folder structure
%
% Usage:
%   vendor = nmr.util.detectVendor('path/to/data');
%
% Returns:
%   vendor - 'Varian', 'Bruker', 'JEOL', or '' (unknown)
%
% Detection rules (checked in order):
%   Varian : folder name ends with .fid AND contains 'fid' + 'procpar'
%   JEOL   : path is a file ending with .jdf
%   Bruker : folder contains 'acqus' (with or without 'fid')

    dataPath = char(dataPath);
    vendor = '';

    if isfile(dataPath)
        % File path: check extension
        [~, ~, ext] = fileparts(dataPath);
        if strcmpi(ext, '.jdf')
            vendor = 'JEOL';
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
