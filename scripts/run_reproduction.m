%% run_reproduction.m — M4.5 Publication Reproduction Validation
%
%  Runs the full pipeline on the 10-cell verification matrix
%  (Bruker/Varian/JEOL × 1H/13C/2D) and produces a PASS/FAIL report.
%
%  This is a developer/QA script. It is NOT part of the normal student
%  workflow. Run it independently from main_nmr.m.
%
%  Usage:
%    cd <repo root>
%    addpath(genpath('src'));
%    run('scripts/run_reproduction.m')
%
%  Output:
%    result/runs/<ts>_reproduction/reproduction_report.json  — machine-readable
%    result/runs/<ts>_reproduction/<ID>_spectrum.png         — per 1D cell
%    result/runs/<ts>_reproduction/<ID>_contour.png          — per 2D cell
%
%  Headless mode (no figures, faster):
%    repReport = nmr.pipeline.runReproduction('Headless', true);
%
%  Note (known limitation):
%    JEOL 1H ppm axes are carrier-relative (carrier != TMS).
%    Absolute peak positions for JEOL data will differ from TMS-referenced
%    literature values until a parser-level solvent referencing is added.
%    Validate relative peak distribution instead of absolute positions.

addpath(genpath('src'));

runDir = nmr.pipeline.makeRunDir('Prefix', 'reproduction');

repReport = nmr.pipeline.runReproduction( ...
    'OutputDir', fullfile(runDir, 'reproduction'), ...
    'Headless', false);

nmr.util.log.info('M4.5 summary: %d PASS / %d FAIL / %d SKIP  (report: %s)', ...
    repReport.summary.nPass, repReport.summary.nFail, repReport.summary.nSkip, ...
    fullfile(repReport.outputDir, 'reproduction_report.json'));
