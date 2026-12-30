function nmrData = replayAnalysis(nmrData, steps)
% nmr.app.replayAnalysis - Apply the recorded analysis steps again
%
% Usage:
%   nmrData = nmr.app.replayAnalysis(nmrData, steps)
%
% Inputs:
%   nmrData - spectrum without the steps, for example after a phase change
%   steps   - cell array in the order of use; each element is a cell array
%             {functionName, name, value, ...} for a function of
%             nmr.processing, such as {'pickPeaks', 'minProm', 0.02}
%
% Output:
%   nmrData - the spectrum with the steps applied

    for k = 1:numel(steps)
        step = steps{k};
        nmrData = feval(['nmr.processing.' step{1}], nmrData, step{2:end});
    end
end
