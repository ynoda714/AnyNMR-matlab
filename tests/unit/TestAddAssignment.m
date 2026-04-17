classdef TestAddAssignment < matlab.unittest.TestCase
% TestAddAssignment  Unit tests for nmr.processing.addAssignment
%
% Tests cover:
%   - Basic: all four ADR-027 required fields created (peak_id, atom_label, source, notes)
%   - Default Source = 'manual', default Notes = ''
%   - Custom Source and Notes via name-value
%   - First call creates nmrData.assignments from scratch
%   - Second call appends (struct array built correctly)
%   - Peak ID and atom label values preserved exactly
%   - Appending to existing assignments grows the array
%   - Error on empty peak_id / empty atom_label
%   - Error on non-char peak_id / non-char atom_label
%   - Integration: validateNmrData passes with valid assignments
%   - Integration: validateNmrData errors on corrupt assignments

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    %% 隨渉隨渉 helpers 隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉

    methods (Access = private)
        function d = baseNmrData(~)
        % Minimal nmrData with no assignments field.
            npts = 16;
            t    = linspace(0, npts/3600, npts)';
            d.raw.fid          = complex(cos(2*pi*100*t), sin(2*pi*100*t));
            d.raw.dim          = 1;
            d.raw.time         = t;
            d.params.bf        = 400.0;
            d.params.sw_hz     = 4000.0;
            d.params.npts      = npts;
            d.params.nucleus   = '1H';
            d.params.ref_ppm   = 0;
            d.proc.isFT        = false;
            d.proc.isPhased    = false;
            d.info.vendor      = 'Bruker';
            d.info.source_path = '/test';
        end
    end

    %% 隨渉隨渉 Required fields 隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉

    methods (Test)
        function testAllRequiredFieldsCreated(testCase)
        % addAssignment must create an entry with all four ADR-027 required fields.
            d = testCase.baseNmrData();
            d = nmr.processing.addAssignment(d, 'ppm_3.45', 'H3a');
            testCase.verifyTrue(isfield(d, 'assignments'), 'assignments field missing');
            a = d.assignments;
            required = {'peak_id', 'atom_label', 'source', 'notes'};
            for k = 1:numel(required)
                testCase.verifyTrue(isfield(a, required{k}), ...
                    sprintf('field "%s" missing (ADR-027)', required{k}));
            end
        end

        function testPeakIdPreserved(testCase)
        % peak_id value must be stored exactly.
            d = testCase.baseNmrData();
            d = nmr.processing.addAssignment(d, 'ppm_7.24', 'Ph');
            testCase.verifyEqual(d.assignments.peak_id, 'ppm_7.24');
        end

        function testAtomLabelPreserved(testCase)
        % atom_label value must be stored exactly.
            d = testCase.baseNmrData();
            d = nmr.processing.addAssignment(d, 'ppm_1.2', 'CH3');
            testCase.verifyEqual(d.assignments.atom_label, 'CH3');
        end

        function testDefaultSourceIsManual(testCase)
        % Default Source is 'manual' (ADR-027).
            d = testCase.baseNmrData();
            d = nmr.processing.addAssignment(d, 'ppm_3.45', 'H3a');
            testCase.verifyEqual(d.assignments.source, 'manual');
        end

        function testDefaultNotesIsEmpty(testCase)
        % Default Notes is '' (ADR-027).
            d = testCase.baseNmrData();
            d = nmr.processing.addAssignment(d, 'ppm_3.45', 'H3a');
            testCase.verifyEqual(d.assignments.notes, '');
        end

        function testCustomSource(testCase)
        % Source='external' must be stored correctly.
            d = testCase.baseNmrData();
            d = nmr.processing.addAssignment(d, 'ppm_3.45', 'H3a', 'Source', 'external');
            testCase.verifyEqual(d.assignments.source, 'external');
        end

        function testCustomNotes(testCase)
        % Non-empty Notes must be stored correctly.
            d = testCase.baseNmrData();
            d = nmr.processing.addAssignment(d, 'ppm_7.24', 'Harom', 'Notes', 'aromatic CH');
            testCase.verifyEqual(d.assignments.notes, 'aromatic CH');
        end

        %% 隨渉隨渉 struct array building 隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉

        function testFirstCallCreatesAssignments(testCase)
        % When no assignments field exists, the first call creates it.
            d = testCase.baseNmrData();
            testCase.verifyFalse(isfield(d, 'assignments'), ...
                'assignments should not exist before call');
            d = nmr.processing.addAssignment(d, 'ppm_3.45', 'H3a');
            testCase.verifyTrue(isfield(d, 'assignments'), ...
                'assignments should exist after call');
        end

        function testTwoCallsBuildsStructArray(testCase)
        % Two calls must produce a 2-element struct array.
            d = testCase.baseNmrData();
            d = nmr.processing.addAssignment(d, 'ppm_3.45', 'H3a');
            d = nmr.processing.addAssignment(d, 'ppm_7.24', 'Harom', 'Notes', 'aromatic');
            testCase.verifyEqual(numel(d.assignments), 2, ...
                'two addAssignment calls should yield 2-element array');
            testCase.verifyEqual(d.assignments(1).peak_id,    'ppm_3.45');
            testCase.verifyEqual(d.assignments(2).peak_id,    'ppm_7.24');
            testCase.verifyEqual(d.assignments(2).notes,      'aromatic');
        end

        function testAppendToExisting(testCase)
        % Calling addAssignment when assignments already has entries must grow the array.
            d = testCase.baseNmrData();
            d = nmr.processing.addAssignment(d, 'ppm_1.0', 'Ha');
            d = nmr.processing.addAssignment(d, 'ppm_2.0', 'Hb');
            d = nmr.processing.addAssignment(d, 'ppm_3.0', 'Hc');
            testCase.verifyEqual(numel(d.assignments), 3);
            testCase.verifyEqual(d.assignments(3).atom_label, 'Hc');
        end

        %% 隨渉隨渉 Error handling 隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉

        function testErrorEmptyPeakId(testCase)
        % Empty peak_id must throw nmr:processing:addAssignment:invalidPeakId.
            d = testCase.baseNmrData();
            testCase.verifyError( ...
                @() nmr.processing.addAssignment(d, '', 'Ha'), ...
                'nmr:processing:addAssignment:invalidPeakId');
        end

        function testErrorEmptyAtomLabel(testCase)
        % Empty atom_label must throw nmr:processing:addAssignment:invalidAtomLabel.
            d = testCase.baseNmrData();
            testCase.verifyError( ...
                @() nmr.processing.addAssignment(d, 'ppm_3.45', ''), ...
                'nmr:processing:addAssignment:invalidAtomLabel');
        end

        function testErrorNonCharPeakId(testCase)
        % Numeric (non-char) peak_id must throw invalidPeakId.
            d = testCase.baseNmrData();
            testCase.verifyError( ...
                @() nmr.processing.addAssignment(d, 3.45, 'Ha'), ...
                'nmr:processing:addAssignment:invalidPeakId');
        end

        function testErrorNonCharAtomLabel(testCase)
        % Numeric (non-char) atom_label must throw invalidAtomLabel.
            d = testCase.baseNmrData();
            testCase.verifyError( ...
                @() nmr.processing.addAssignment(d, 'ppm_3.45', 42), ...
                'nmr:processing:addAssignment:invalidAtomLabel');
        end

        %% 隨渉隨渉 Integration with validateNmrData 隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉隨渉

        function testValidateNmrDataPassesWithValidAssignment(testCase)
        % validateNmrData must not error when assignments has valid ADR-027 structure.
            d = testCase.baseNmrData();
            d = nmr.processing.addAssignment(d, 'ppm_3.45', 'H3a', 'Notes', 'confirmed');
            testCase.verifyWarningFree(@() nmr.io.validateNmrData(d));
        end

        function testValidateNmrDataErrorOnCorruptAssignment(testCase)
        % validateNmrData must error when an assignments entry is missing a required field.
            d = testCase.baseNmrData();
            d = nmr.processing.addAssignment(d, 'ppm_3.45', 'H3a');
            % Corrupt: remove a required field
            d.assignments = rmfield(d.assignments, 'source');
            testCase.verifyError( ...
                @() nmr.io.validateNmrData(d), ...
                'nmr:io:validateNmrData:assignmentsMissingField');
        end

    end
end
