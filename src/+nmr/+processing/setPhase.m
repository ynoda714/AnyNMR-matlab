function nmrData = setPhase(phaseRef, ph0, ph1)
% nmr.processing.setPhase  Set absolute phase values relative to a reference.
ph0d = ph0 - phaseRef.proc.ph0;
ph1d = ph1 - phaseRef.proc.ph1;
nmrData = nmr.processing.correctPhase(phaseRef, ph0d, ph1d);
end
