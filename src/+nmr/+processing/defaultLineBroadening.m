function lb = defaultLineBroadening(nucleus)
% nmr.processing.defaultLineBroadening  Return the default line broadening.
switch upper(strtrim(nucleus))
    case '13C',  lb = 2.0;
    case '19F',  lb = 1.0;
    case '31P',  lb = 5.0;
    otherwise,   lb = 0.5;   % 1H default
end
end
