function d = downsampleForDisplay(nmrData, maxF2, maxF1)
% nmr.app.downsampleForDisplay  Downsample 2D data for display only.
d = nmrData;
[nF2, nF1] = size(nmrData.spec.data);
stepF2 = max(1, floor(nF2 / maxF2));
stepF1 = max(1, floor(nF1 / maxF1));
if stepF2 > 1 || stepF1 > 1
    idxF2 = 1:stepF2:nF2;
    idxF1 = 1:stepF1:nF1;
    d.spec.data   = nmrData.spec.data(idxF2, idxF1);
    d.spec.ppm    = nmrData.spec.ppm(idxF2);
    d.spec.hz     = nmrData.spec.hz(idxF2);
    d.spec.ppm_f1 = nmrData.spec.ppm_f1(idxF1);
    d.spec.hz_f1  = nmrData.spec.hz_f1(idxF1);
end
end
