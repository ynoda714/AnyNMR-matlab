classdef TestDocLinks < matlab.unittest.TestCase
% TestDocLinks - Links between the public documents resolve and lead somewhere.
%
%   In the public repository an unpublished target does not exist. In the
%   development repository the private list of the publish manifest is used too.

    properties (Constant)
        ROOT = fileparts(fileparts(fileparts(mfilename('fullpath'))))
        PATTERNS = ["README.md", "CHANGELOG.md", "CONTRIBUTING.md", ...
            "THIRD_PARTY_NOTICES.md", "docs/*.md", "docs/ja/*.md"]
    end

    methods (Test)
        function targetsAndAnchorsExist(testCase)
            testCase.assertNotEmpty(testCase.links("README.md"));
            for doc = testCase.documents()'
                for link = testCase.links(doc)'
                    [target, anchor] = splitLink(link, doc);
                    file = fullfile(testCase.ROOT, target);
                    if ~isfile(file) && ~isfolder(file)
                        testCase.verifyFail(doc + " -> " + link + " (no such file)");
                    elseif anchor ~= "" && endsWith(target, ".md")
                        testCase.verifyTrue(ismember(anchor, anchors(readText(file))), ...
                            doc + " -> " + link + " (no such heading)");
                    end
                end
            end
        end

        function noLinkToPrivateFiles(testCase)
            private = "docs/dev/**";
            manifest = fullfile(testCase.ROOT, 'config', 'publish_manifest.json');
            if isfile(manifest)
                private = string(jsondecode(fileread(manifest)).private);
            end
            expr = "^(" + strjoin(replace(regexptranslate("escape", private), ...
                "\*\*", ".*"), "|") + ")$";
            for doc = testCase.documents()'
                for link = testCase.links(doc)'
                    target = splitLink(link, doc);
                    testCase.verifyEmpty(regexp(target, expr, "once"), doc + " -> " + link);
                end
            end
        end

        function documentsStartWithReadmeLinkAndLanguageSwitch(testCase)
            docs = testCase.documents();
            for doc = docs'
                lines = splitlines(readText(fullfile(testCase.ROOT, doc)));
                lines = lines(strip(lines) ~= "");
                head = strjoin(lines(1:min(3, end)), newline);
                targets = arrayfun(@(l) splitLink(l, doc), linksIn(head));
                if startsWith(doc, "docs/ja/")
                    readme = "docs/ja/README.ja.md";
                    other = erase(extractAfter(doc, "docs/ja/"), ".ja.md") + ".md";
                    if other ~= "CHANGELOG.md" && other ~= "README.md"
                        other = "docs/" + other;
                    end
                else
                    readme = "README.md";
                    [~, name] = fileparts(doc);
                    other = "docs/ja/" + name + ".ja.md";
                end
                if doc ~= readme
                    testCase.verifyTrue(ismember(readme, targets), doc + ": no link to " + readme);
                end
                if ismember(other, docs)
                    testCase.verifyTrue(ismember(other, targets), doc + ": no link to " + other);
                end
            end
        end

        function everyDocumentIsWithinTwoStepsOfReadme(testCase)
            reached = "README.md";
            for step = 1:2
                for doc = reached(:)'
                    if ~endsWith(doc, ".md") || ~isfile(fullfile(testCase.ROOT, doc))
                        continue
                    end
                    next = arrayfun(@(l) splitLink(l, doc), testCase.links(doc));
                    reached = union(reached, next);
                end
            end
            missing = setdiff(testCase.documents(), reached);
            testCase.verifyEmpty(missing, strjoin(missing, newline));
        end
    end

    methods (Access = private)
        function files = documents(testCase)
            files = strings(0, 1);
            for p = testCase.PATTERNS
                found = dir(fullfile(testCase.ROOT, p));
                folder = extractBefore(p, max([0, strfind(p, "/")]) + 1);
                files = [files; folder + string({found.name})']; %#ok<AGROW>
            end
        end

        function out = links(testCase, doc)
            out = linksIn(readText(fullfile(testCase.ROOT, doc)));
        end
    end
end

function txt = readText(file)
    txt = string(fileread(file, Encoding="UTF-8"));
    txt = erase(txt, [string(char(65279)), string(char(13))]);
end

function out = linksIn(txt)
    % Relative link targets outside code.
    txt = regexprep(txt, "^[ \t]*```.*?^[ \t]*```", "", "lineanchors");
    txt = regexprep(txt, "`[^`\n]*`", "");
    tok = regexp(txt, "\]\(([^)\s]+)", "tokens");
    out = strings(0, 1);
    for k = 1:numel(tok)
        out(end+1, 1) = string(tok{k}{1}); %#ok<AGROW>
    end
    % Web addresses and the GitHub issue pages are not files.
    out = out(~startsWith(out, ["http://", "https://", "mailto:"]) & ~contains(out, "../issues/"));
end

function [target, anchor] = splitLink(link, doc)
    parts = split(link, "#");
    anchor = "";
    if numel(parts) > 1, anchor = parts(2); end
    if parts(1) == ""
        target = doc;
        return
    end
    joined = split(parts(1), "/");
    folders = split(doc, "/");
    stack = reshape(folders(1:end-1), [], 1);
    for s = joined(:)'
        if s == ".."
            stack = reshape(stack(1:end-1), [], 1);
        elseif s ~= "." && s ~= ""
            stack(end+1, 1) = s; %#ok<AGROW>
        end
    end
    target = strjoin(stack, "/");
end

function out = anchors(txt)
    % Heading anchors as GitHub makes them.
    txt = regexprep(txt, "^[ \t]*```.*?^[ \t]*```", "", "lineanchors");
    heads = regexp(txt, "^#{1,6} +([^\n]*)", "tokens", "lineanchors");
    out = strings(0, 1);
    for k = 1:numel(heads)
        h = lower(strip(string(heads{k}{1})));
        h = regexprep(h, "\[([^\]]*)\]\([^)]*\)", "$1");
        % Keep letters of any script, digits, spaces, hyphens and underscores.
        c = char(h);
        keep = isstrprop(c, 'alphanum') | c == ' ' | c == '-' | c == '_' ...
            | c == char(12540);
        slug = replace(string(c(keep)), " ", "-");
        n = sum(out == slug | startsWith(out, slug + "-" + digitsPattern + textBoundary));
        if n > 0, slug = slug + "-" + n; end
        out(end+1, 1) = slug; %#ok<AGROW>
    end
end
