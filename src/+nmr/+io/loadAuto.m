function nmrData = loadAuto(dataPath)
% nmr.io.loadAuto - Auto-detect NMR vendor and load data
%
% Usage:
%   nmrData = nmr.io.loadAuto('path/to/data');
%
% Input:
%   dataPath - Path to NMR data: a folder (Bruker/Varian) or a file
%              (.jdf for JEOL, .jdx/.dx for JCAMP-DX, .nmrML for nmrML)
%
% Output:
%   nmrData - Standard nmrData structure (see docs/function_reference.md)
%
% Detection is delegated to nmr.util.detectVendor. The appropriate
% loader (loadBruker, loadVarian, loadJeol, loadJcampDx, loadNmrMl)
% is then called automatically.
%
% Errors:
%   nmr:io:loadAuto:unknownVendor - Vendor could not be determined.
%     Check that the path points to a valid NMR dataset.
%
% See also: nmr.util.detectVendor, nmr.io.loadBruker, nmr.io.loadVarian,
%           nmr.io.loadJeol, nmr.io.loadJcampDx, nmr.io.loadNmrMl

    vendor = nmr.util.detectVendor(dataPath);

    switch lower(vendor)
        case 'bruker'
            nmrData = nmr.io.loadBruker(dataPath);
        case 'varian'
            nmrData = nmr.io.loadVarian(dataPath);
        case 'jeol'
            nmrData = nmr.io.loadJeol(dataPath);
        case 'jcamp-dx'
            nmrData = nmr.io.loadJcampDx(dataPath);
        case 'nmrml'
            nmrData = nmr.io.loadNmrMl(dataPath);
        otherwise
            error('nmr:io:loadAuto:unknownVendor', ...
                ['Cannot determine NMR vendor for: %s\n' ...
                 'Supported: Bruker folder (acqus), Varian .fid folder, ' ...
                 'JEOL .jdf, JCAMP-DX .jdx/.dx, nmrML .nmrML'], dataPath);
    end
end
