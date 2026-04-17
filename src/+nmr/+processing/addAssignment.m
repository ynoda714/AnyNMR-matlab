function nmrData = addAssignment(nmrData, peak_id, atom_label, varargin)
% nmr.processing.addAssignment  Append a manual assignment entry to nmrData.assignments.
%
%   nmrData = nmr.processing.addAssignment(nmrData, peak_id, atom_label)
%   nmrData = nmr.processing.addAssignment(nmrData, peak_id, atom_label, 'Source', 'external')
%   nmrData = nmr.processing.addAssignment(nmrData, peak_id, atom_label, 'Notes', 'aromatic CH')
%
%   Required:
%     peak_id    (char) - Peak identifier. Recommended format: 'ppm_3.45' (1D)
%                         or 'F2_3.45_F1_72.3' (2D). Any non-empty char is accepted.
%     atom_label (char) - Atom/group label, e.g. 'H3a', 'C7', 'NH'.
%
%   Name-Value:
%     'Source'  (char, default 'manual') - Origin: 'manual' or 'external'.
%     'Notes'   (char, default '')       - Supplementary information.
%                                          Empty string '' is valid.
%
%   The function appends a struct entry with the ADR-027 minimum fields
%   (peak_id, atom_label, source, notes) to nmrData.assignments.
%   If nmrData.assignments does not exist or is empty, it is created.
%   If it already has entries, the new entry is appended (end+1).
%
%   See also: nmr.processing.detectCorrelations (ADR-023, ADR-027)

    %% ---- Input validation ------------------------------------------------
    if (~ischar(peak_id) && ~isstring(peak_id)) || isempty(peak_id)
        error('nmr:processing:addAssignment:invalidPeakId', ...
            'peak_id must be a non-empty char or string');
    end
    if (~ischar(atom_label) && ~isstring(atom_label)) || isempty(atom_label)
        error('nmr:processing:addAssignment:invalidAtomLabel', ...
            'atom_label must be a non-empty char or string');
    end

    p = inputParser;
    addParameter(p, 'Source', 'manual', @(x) ischar(x) || isstring(x));
    addParameter(p, 'Notes',  '',       @(x) ischar(x) || isstring(x));
    parse(p, varargin{:});

    %% ---- Build entry (ADR-027 minimum structure) -------------------------
    entry.peak_id    = peak_id;
    entry.atom_label = atom_label;
    entry.source     = p.Results.Source;
    entry.notes      = p.Results.Notes;

    %% ---- Append to nmrData.assignments -----------------------------------
    if ~isfield(nmrData, 'assignments') || isempty(nmrData.assignments)
        nmrData.assignments = entry;
    else
        nmrData.assignments(end+1) = entry;
    end

    nmr.util.log.info('addAssignment: peak_id="%s" atom="%s" source="%s"', ...
        peak_id, atom_label, p.Results.Source);
end
