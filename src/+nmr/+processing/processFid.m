function nmrData = processFid(nmrData, winFunc, lb, zf)
% nmr.processing.processFid  Apply windowing, zero filling, and FFT.
nmrData = nmr.processing.applyWindow(nmrData, winFunc, 'lb', lb);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', zf);
nmrData = nmr.processing.transformFid(nmrData);
end
