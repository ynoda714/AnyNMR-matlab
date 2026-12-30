function plotFidRow(nmrData, ax)
% nmr.app.plotFidRow  Plot the first FID row of a 2D dataset.
fid1 = nmrData.raw.fid(1, :);
npts = length(fid1);
swHz = nmrData.params.sw_hz;
t    = (0:npts-1) / swHz;
plot(ax, t * 1e3, real(fid1));
xlabel(ax, 'Time (ms)');
ylabel(ax, 'Intensity');
title(ax, sprintf('FID — row 1 of %d (F2 dimension)', size(nmrData.raw.fid, 1)));
end
