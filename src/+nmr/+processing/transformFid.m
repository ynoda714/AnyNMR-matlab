function nmrData = transformFid(nmrData)
% nmr.processing.transformFid  Transform a 1D or 2D FID.
if nmrData.raw.dim == 2
    nmrData = nmr.processing.doFFT2D(nmrData);
else
    nmrData = nmr.processing.doFFT(nmrData);
end
end
