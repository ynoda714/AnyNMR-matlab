function writeSyntheticJdf(jdfPath, params, payload, varargin)
% writeSyntheticJdf - Write a JDF file that follows the JEOL Delta layout
%
% Usage:
%   writeSyntheticJdf(path, params, payload)
%   writeSyntheticJdf(path, params, payload, 'axisType', [3 3], ...)
%
% Inputs:
%   jdfPath - output file
%   params  - cell array N x 3: {name, value, unit}
%             value: char, integer (int32) or double
%             unit : '', 'Hz', 'kHz', 'MHz' or 'ppm'
%   payload - data values in the order they are stored in the file (column)
%
% Options:
%   'points'       stored points per dimension    (default numel(payload)/2)
%   'validPoints'  valid points per dimension     (default: points)
%   'axisType'     axis type per dimension        (default 3, complex)
%   'dataFormat'   1 = 1-D, 2 = 2-D, 12 = small 2-D (default 1)
%   'precision'    'float64' (default) or 'float32'
%   'dataUnit'     unit of the first axis, 2 header bytes (default [1 28], seconds;
%                  processed spectra have [1 26], ppm)
%   'dataOrder'    byte order of the parameter table and data block:
%                  'ieee-le' (default) or 'ieee-be'
%
% Layout: fixed header (big-endian), parameter table at byte 1360 (64-byte
% records), data block; both follow 'dataOrder'.

    p = inputParser;
    addParameter(p, 'points',      []);
    addParameter(p, 'validPoints', []);
    addParameter(p, 'axisType',    3);
    addParameter(p, 'dataFormat',  1);
    addParameter(p, 'precision',   'float64');
    addParameter(p, 'dataUnit',    [1 28]);
    addParameter(p, 'dataOrder',   'ieee-le');
    parse(p, varargin{:});
    opt = p.Results;

    points = opt.points;
    if isempty(points), points = numel(payload) / 2; end
    valid = opt.validPoints;
    if isempty(valid), valid = points; end

    paramStart = 1360;
    nParams    = size(params, 1);
    dataStart  = paramStart + 16 + 64 * nParams;
    width      = 8;
    if strcmp(opt.precision, 'float32'), width = 4; end
    dataLength = numel(payload) * width;

    fid = fopen(jdfPath, 'w', 'ieee-be');
    assert(fid ~= -1, 'writeSyntheticJdf:cantCreate', 'Cannot create %s', jdfPath);
    closer = onCleanup(@() fclose(fid));

    fwrite(fid, zeros(1, paramStart, 'uint8'), 'uint8');
    putAt(fid, 0,    uint8('JEOL.NMR'), 'uint8');
    little = strcmp(opt.dataOrder, 'ieee-le');
    putAt(fid, 8,    uint8([little 1 0]), 'uint8');   % data byte order, version 1.0
    putAt(fid, 12,   numel(points),     'uint8');
    typeByte = opt.dataFormat + 64 * strcmp(opt.precision, 'float32');
    putAt(fid, 14,   typeByte,          'uint8');
    putAt(fid, 24,   opt.axisType,      'uint8');
    putAt(fid, 32,   opt.dataUnit,      'uint8');
    putAt(fid, 176,  pad(points, 1),    'uint32');
    putAt(fid, 208,  zeros(1, 8),       'uint32');
    putAt(fid, 240,  pad(valid - 1, 0), 'uint32');
    putAt(fid, 1212, [paramStart, 16 + 64 * nParams], 'uint32');
    putAt(fid, 1284, dataStart,         'uint32');
    putAt(fid, 1288, uint64(dataLength), 'uint64');

    fseek(fid, paramStart, 'bof');
    fwrite(fid, [64, 0, nParams - 1, 64 * nParams], 'uint32', 0, opt.dataOrder);
    for k = 1:nParams
        writeRecord(fid, params{k, 1}, params{k, 2}, params{k, 3}, opt.dataOrder);
    end
    fwrite(fid, payload, opt.precision, 0, opt.dataOrder);
end

function v = pad(v, fill)
    v = [v(:).', repmat(fill, 1, 8 - numel(v))];
end

function putAt(fid, offset, value, type)
    fseek(fid, offset, 'bof');
    fwrite(fid, value, type, 0, 'ieee-be');
end

function writeRecord(fid, name, value, unit, order)
    units = zeros(1, 10, 'uint8');
    switch unit
        case 'Hz',  units(1:2) = [1, 13];
        case 'kHz', units(1:2) = [241, 13];   % prefix nibble -1
        case 'MHz', units(1:2) = [225, 13];   % prefix nibble -2
        case 'ppm', units(1:2) = [1, 26];
    end
    fwrite(fid, zeros(1, 6, 'uint8'), 'uint8');
    fwrite(fid, units, 'uint8');
    field = zeros(1, 16, 'uint8');
    if ischar(value)
        n = min(16, numel(value));
        field(1:n) = uint8(value(1:n));
        fwrite(fid, field, 'uint8');
        valueType = 0;
    elseif isinteger(value)
        fwrite(fid, value, 'int32', 0, order);
        fwrite(fid, field(1:12), 'uint8');
        valueType = 1;
    else
        fwrite(fid, value, 'float64', 0, order);
        fwrite(fid, field(1:8), 'uint8');
        valueType = 2;
    end
    fwrite(fid, valueType, 'uint32', 0, order);
    label = zeros(1, 28, 'uint8');
    label(1:numel(name)) = uint8(name);
    fwrite(fid, label, 'uint8');
end
