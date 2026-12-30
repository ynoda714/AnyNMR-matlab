classdef TestDocPairs < matlab.unittest.TestCase
% TestDocPairs - Each English document and its Japanese counterpart match.
%
%   Compares the structure, not the wording: heading levels, table lines,
%   numbers, and code without its comments. Numbers are compared as sets, so a
%   value that moved to the wrong place is not detected.

    properties (Constant)
        ROOT = fileparts(fileparts(fileparts(mfilename('fullpath'))))
    end

    methods (Test)
        function bothLanguagesExist(testCase)
            pairs = testCase.pairs();
            missing = pairs(~isfile(fullfile(testCase.ROOT, pairs)));
            testCase.verifyEmpty(missing, strjoin(missing, newline));
        end

        function headingLevelsMatch(testCase)
            testCase.compare(@headingLevels);
        end

        function tableLineCountsMatch(testCase)
            testCase.compare(@tableLines);
        end

        function numbersMatch(testCase)
            testCase.compare(@numbers);
        end

        function codeMatches(testCase)
            testCase.compare(@codeLines);
        end
    end

    methods (Access = private)
        function p = pairs(testCase)
            % N-by-2 paths relative to the root: [English, Japanese].
            en = dir(fullfile(testCase.ROOT, 'docs', '*.md'));
            ja = dir(fullfile(testCase.ROOT, 'docs', 'ja', '*.ja.md'));
            names = union(erase(string({en.name}), ".md"), ...
                erase(string({ja.name}), ".ja.md"));
            names = setdiff(names(:), ["README"; "CHANGELOG"]);
            p = ["README.md",    "docs/ja/README.ja.md"
                 "CHANGELOG.md", "docs/ja/CHANGELOG.ja.md"
                 "docs/" + names + ".md", "docs/ja/" + names + ".ja.md"];
        end

        function compare(testCase, extract)
            pairs = testCase.pairs();
            for k = 1:size(pairs, 1)
                files = fullfile(testCase.ROOT, pairs(k, :));
                if ~all(isfile(files)), continue, end
                en = extract(readText(files(1)));
                ja = extract(readText(files(2)));
                if isequal(en, ja), continue, end
                testCase.verifyFail(sprintf('%s\n  en only: %s\n  ja only: %s', pairs(k, 1), ...
                    strjoin(setdiff(en, ja), ' | '), strjoin(setdiff(ja, en), ' | ')));
            end
        end
    end
end

function txt = readText(file)
    txt = string(fileread(file, Encoding="UTF-8"));
    txt = erase(txt, [string(char(65279)), string(char(13))]);
end

function txt = prose(txt)
    % The text without fenced code blocks.
    txt = regexprep(txt, "^[ \t]*```.*?^[ \t]*```", "", "lineanchors");
end

function out = headingLevels(txt)
    marks = regexp(prose(txt), "^#+(?= )", "match", "lineanchors");
    out = strjoin(string(strlength(string(marks))), "");
end

function out = tableLines(txt)
    out = string(numel(regexp(prose(txt), "^\|", "match", "lineanchors")));
end

function out = numbers(txt)
    % "1,055" and "1055" are the same number.
    txt = regexprep(txt, "(?<=\d),(?=\d{3}(?!\d))", "");
    out = unique(string(regexp(txt, "\d+(?:[.,]\d+)*", "match")));
    out = out(:);
end

function out = codeLines(txt)
    % Untagged blocks hold diagrams and sample output, which are translated.
    blocks = regexp(txt, "^[ \t]*```\w+.*?^[ \t]*```", "match", "lineanchors");
    out = strings(0, 1);
    for b = string(blocks)
        out = [out; splitlines(b)]; %#ok<AGROW>
    end
    out = strip(regexprep(out, "(^|\s)[%#].*$", ""));
    out = out(out ~= "");
end
