classdef TestDocConsistency < matlab.unittest.TestCase
% TestDocConsistency - The documents name the functions and tests that exist.
%
%   nmr.app is internal to the app: it is left out of the catalog and reference.
%   Signatures are read from the table rows `fn` | `[out =] nmr.pkg.fn(args)`.

    properties (Constant)
        ROOT = fileparts(fileparts(fileparts(mfilename('fullpath'))))
    end

    properties (TestParameter)
        catalog   = {'docs/function_catalog.md', 'docs/ja/function_catalog.ja.md'}
        reference = {'docs/function_reference.md', 'docs/ja/function_reference.ja.md'}
        testList  = {'docs/test_catalog.md', 'docs/ja/test_catalog.ja.md'}
    end

    methods (Test)
        function catalogListsTheFunctions(testCase, catalog)
            testCase.verifySameNames(catalog);
        end

        function referenceListsTheFunctions(testCase, reference)
            testCase.verifySameNames(reference);
        end

        function catalogCountsMatch(testCase, catalog)
            txt = testCase.readText(catalog);
            names = testCase.publicFunctions();
            heads = regexp(txt, "^## +nmr\.(\w+)[^\n]*?[\(" + char(65288) + "](\d+)", ...
                "tokens", "lineanchors");
            testCase.verifyNotEmpty(heads);
            for k = 1:numel(heads)
                pkg = string(heads{k}{1});
                testCase.verifyEqual(str2double(heads{k}{2}), ...
                    sum(startsWith(names, pkg + ".")), catalog + ": nmr." + pkg);
            end
            total = regexp(txt, "\*\*(\d+)\s*(?:functions|" + char([38306 25968]) + ")\*\*", ...
                "tokens", "once");
            testCase.verifyEqual(str2double(total), numel(names), catalog + ": total");
        end

        function namedFunctionsExist(testCase)
            files = ["README.md", "CONTRIBUTING.md", "THIRD_PARTY_NOTICES.md", "main_nmr.m"];
            for p = ["docs/*.md", "docs/ja/*.md"]
                found = dir(fullfile(testCase.ROOT, p));
                files = [files, extractBefore(p, "*") + string({found.name})]; %#ok<AGROW>
            end
            % CHANGELOG files describe history and are not scanned.
            files = files(~contains(files, "CHANGELOG"));
            for f = files
                tok = regexp(testCase.readText(f), "(?<![\w.])nmr\.(\w+)\.(\w+)", "tokens");
                for k = 1:numel(tok)
                    rel = "src/+nmr/+" + tok{k}{1} + "/" + tok{k}{2} + ".m";
                    testCase.verifyTrue(isfile(fullfile(testCase.ROOT, rel)), ...
                        f + ": nmr." + tok{k}{1} + "." + tok{k}{2});
                end
            end
        end

        function signaturesMatchTheCode(testCase, catalog, reference)
            for doc = string({catalog, reference})
                rows = regexp(testCase.readText(doc), ...
                    "(?:\| *|<br>)`((?:(?:\[[^\]`]*\]|\w+)\s*=\s*)?)nmr\.(\w+)\.(\w+)\(([^`]*)\)`(?= *\||<br>)", "tokens");
                testCase.verifyNotEmpty(rows);
                for k = 1:numel(rows)
                    testCase.verifySignature(doc, string(rows{k}));
                end
            end
        end

        function optionNamesAreInTheCode(testCase, reference)
            % Every quoted word in the options column appears in the function.
            lines = splitlines(testCase.readText(reference));
            for line = lines(startsWith(lines, "|"))'
                cells = split(line, " | ");
                if numel(cells) < 3, continue, end
                tok = regexp(cells(2), "nmr\.(\w+)\.(\w+)\(", "tokens", "once");
                if isempty(tok), continue, end
                file = fullfile(testCase.ROOT, "src", "+nmr", "+" + tok(1), tok(2) + ".m");
                if ~isfile(file), continue, end
                code = fileread(file);
                words = regexp(cells(3), "'([A-Za-z_]\w*)'", "tokens");
                for k = 1:numel(words)
                    w = string(words{k}{1});
                    pattern = "['""]" + w + "['""]|\.\s*" + w + "\>";
                    testCase.verifyNotEmpty(regexpi(code, pattern, 'once'), ...
                        reference + ": nmr." + tok(1) + "." + tok(2) + " '" + w + "'");
                end
            end
        end

        function testCatalogListsTheTestClasses(testCase, testList)
            found = dir(fullfile(testCase.ROOT, 'tests', 'unit', 'Test*.m'));
            classes = erase(string({found.name})', ".m");
            txt = testCase.readText(testList);
            rows = regexp(txt, "^\| *`(Test\w+)`", "tokens", "lineanchors");
            listed = string(cellfun(@(c) c{1}, rows, 'UniformOutput', false))';
            testCase.verifyEmpty(setdiff(classes, listed), testList + " lacks classes");
            testCase.verifyEmpty(setdiff(listed, classes), testList + " lists missing classes");
        end

        function testCatalogCountsMatch(testCase, testList)
            suite = testsuite(fullfile(testCase.ROOT, 'tests', 'unit'));
            names = string({suite.Name});
            nClasses = numel(unique(extractBefore(names, "/")));
            nRepro = sum(startsWith(names, "TestReproduction/"));
            txt = replace(testCase.readText(testList), ",", "");
            head = extractBefore(txt, newline + "---" + newline + newline + "## ");
            numbers = string(regexp(head, "\d+", "match"));
            for expected = [nClasses, numel(suite), numel(suite) - nRepro, nRepro]
                testCase.verifyTrue(ismember(string(expected), numbers), ...
                    sprintf('%s: %d is not in the summary', testList, expected));
            end
        end
    end

    methods (Access = private)
        function txt = readText(testCase, name)
            txt = string(fileread(fullfile(testCase.ROOT, name), Encoding="UTF-8"));
            txt = erase(txt, [string(char(65279)), string(char(13))]);
        end

        function names = publicFunctions(testCase)
            % "package.function" for every file of src/+nmr except the app.
            found = dir(fullfile(testCase.ROOT, 'src', '+nmr', '+*', '*.m'));
            [~, pkg] = fileparts(string({found.folder}));
            names = extractAfter(pkg, "+") + "." + erase(string({found.name}), ".m");
            names = names(~startsWith(names, "app."))';
        end

        function verifySameNames(testCase, doc)
            tok = regexp(testCase.readText(doc), ...
                "^\|[^\n]*?`(?:classdef +|[^`\n]*=\s*)?nmr\.(\w+)\.(\w+)", "tokens", "lineanchors");
            documented = unique(string(cellfun(@(c) c{1} + "." + c{2}, tok, ...
                'UniformOutput', false)))';
            names = testCase.publicFunctions();
            testCase.verifyEmpty(setdiff(names, documented), doc + " lacks functions");
            testCase.verifyEmpty(setdiff(documented, names), doc + " lists missing functions");
        end

        function verifySignature(testCase, doc, row)
            [outputs, pkg, name, args] = deal(row(1), row(2), row(3), row(4));
            label = doc + ": nmr." + pkg + "." + name + "(" + args + ")";
            file = fullfile(testCase.ROOT, "src", "+nmr", "+" + pkg, name + ".m");
            if ~isfile(file)
                testCase.verifyFail(label + " has no file");
                return
            end
            code = erase(string(fileread(file, Encoding="UTF-8")), [string(char(13)), string(char(65279))]);
            code = regexprep(code, "\.\.\.[^\n]*\n", " ");
            decl = regexp(code, "^[ \t]*function[ \t]+((?:(?:\[[^\]]*\]|\w+)[ \t]*=[ \t]*)?)" ...
                + name + "[ \t]*\(([^)]*)\)", "tokens", "once", "lineanchors");
            if isempty(decl)
                testCase.verifyFail(label + ": no declaration of " + name);
                return
            end
            declOut = words(erase(decl(1), "="));
            declIn = words(decl(2));
            % A struct filled in an arguments block holds name-value options.
            blocks = regexp(code, "^[ \t]*arguments\>.*?^[ \t]*end\>", "match", "lineanchors");
            blocks = strjoin([string(blocks), ""], newline);
            isOptions = arrayfun(@(a) a == "varargin" || ~isempty(regexp(blocks, ...
                "^[ \t]*" + a + "\.\w+", "once", "lineanchors")), declIn);
            positional = declIn(~isOptions);
            docIn = words(args);
            open = any(docIn == "...");
            docIn = docIn(docIn ~= "...");
            testCase.verifyEqual(docIn, positional, label + ": arguments");
            testCase.verifyEqual(open, any(isOptions), label + ": options ('...')");
            if ~isequal(declOut, "varargout")
                testCase.verifyEqual(numel(words(erase(outputs, "="))), numel(declOut), ...
                    label + ": outputs");
            end
        end
    end
end

function out = words(text)
    out = strip(split(erase(string(text), ["[", "]"]), ","))';
    out = out(out ~= "");
    out = reshape(out, 1, []);
end
