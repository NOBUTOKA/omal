classdef OmalTest < matlab.unittest.TestCase
    % OmalTest Verify the entry points of the omal class.
    %   Each entry point forwards its arguments to the class that implements it and stays reachable beside the omal namespace.

    methods (Test)
        % Guarantee: each entry point returns what the method it calls returns for the same arguments, including optional and name-value arguments.
        % Failure mode: an entry point drops blocks or FileOmitsFunctionEnds, calls the wrong method, or loses the second output of parseLiteral.
        function entryPointsForwardTheirArguments(testCase)
            % entryPointsForwardTheirArguments Compare each entry point with the method it calls.
            source = join(["x = 1" "end" "function f" "y = 2"], newline);
            expected = omal.MatlabLexicalScanner.splitStatements(source, "function", ...
                FileOmitsFunctionEnds=true);
            actual = omal.splitStatements(source, "function", FileOmitsFunctionEnds=true);
            testCase.verifyEqual([actual.Text], [expected.Text]);
            testCase.verifyEqual({actual.Blocks}, {expected.Blocks});
            testCase.verifyEqual(omal.analyzeBlocks(actual), omal.SourceBlocks.analyze(expected));
            testCase.verifyEqual(omal.tokenizeText("a(1)'"), ...
                omal.MatlabLexicalScanner.tokenizeText("a(1)'"));
            [value, isLiteral] = omal.parseLiteral("{'on', 2}");
            testCase.verifyEqual(value, {'on', 2});
            testCase.verifyTrue(isLiteral);
            [~, isLiteral] = omal.parseLiteral("[1 2] + 1");
            testCase.verifyFalse(isLiteral);
            testCase.verifyEqual(omal.encodeLiteral(int8(5)), omal.LiteralEncoder.encode(int8(5)));
        end

        % Guarantee: each entry point declares the same arguments blocks, statement for statement, as the method it calls, and every entry point is compared.
        % Failure mode: the called method gains an argument or changes a default, class, or validator, and the entry point keeps the old declaration, so it hides the new argument or passes the old default.
        function entryPointsDeclareTheArgumentsOfTheirTargets(testCase)
            % entryPointsDeclareTheArgumentsOfTheirTargets Compare the arguments blocks read from the source files.
            %   omal reads the files, so the declarations are compared without running them.
            targets = ["splitStatements" "omal.MatlabLexicalScanner.splitStatements"; ...
                "tokenizeText" "omal.MatlabLexicalScanner.tokenizeText"; ...
                "analyzeBlocks" "omal.SourceBlocks.analyze"; ...
                "parseLiteral" "omal.MatlabLiteralParser.parse"; ...
                "encodeLiteral" "omal.LiteralEncoder.encode"];
            entryPoints = string({meta.class.fromName("omal").MethodList.Name});
            entryPoints = setdiff(entryPoints(entryPoints ~= "empty"), "omal");
            testCase.verifyEqual(sort(targets(:, 1)), sort(entryPoints(:)));
            for row = 1:size(targets, 1)
                [file, name] = OmalTest.definition(targets(row, 2));
                expected = OmalTest.argumentStatements(file, name);
                actual = OmalTest.argumentStatements(which("omal"), targets(row, 1));
                testCase.verifyNotEmpty(actual, targets(row, 1));
                testCase.verifyEqual(actual, expected, targets(row, 1));
            end
        end

        % Guarantee: no function or class in the omal namespace has the name of an omal entry point.
        % Failure mode: a file such as +omal/parseLiteral.m is added, and MATLAB silently calls it instead of the entry point, because a namespace member takes precedence over a static method of the same name.
        function namespaceMembersDoNotHideEntryPoints(testCase)
            % namespaceMembersDoNotHideEntryPoints Compare the entry point names with the namespace members.
            entryPoints = string({meta.class.fromName("omal").MethodList.Name});
            namespace = meta.package.fromName("omal");
            members = [string({namespace.FunctionList.Name}), string({namespace.ClassList.Name})];
            members = erase(members, textBoundary("start") + "omal.");
            testCase.assertNotEmpty(members);
            testCase.verifyEmpty(intersect(entryPoints, members));
        end

        % Guarantee: omal cannot be instantiated.
        % Failure mode: the Abstract attribute is dropped, and omal() returns an object that has no purpose.
        function omalHasNoInstances(testCase)
            % omalHasNoInstances Call the constructor from outside the class.
            testCase.verifyError(@() omal(), "MATLAB:class:abstract");
        end
    end

    methods (Static, Access = private)
        function [file, name] = definition(target)
            % definition Find the file and function name that define a qualified name.
            %   [file, name] = definition(target) reads target, such as
            %   "omal.SourceBlocks.analyze", as a static method when the part before
            %   its last dot is a class, and as a namespace function otherwise.
            arguments (Input)
                target (1, 1) string
            end
            arguments (Output)
                file (1, 1) string
                name (1, 1) string
            end
            parts = split(target, ".");
            owner = join(parts(1:end - 1), ".");
            name = parts(end);
            if ~isempty(meta.class.fromName(owner))
                file = which(owner);
            else
                file = which(target);
            end
        end

        function texts = argumentStatements(file, name)
            % argumentStatements Return the statements of the arguments blocks of one function.
            %   texts = argumentStatements(file, name) reads file with omal and returns the
            %   text of every statement in the arguments blocks of the function name,
            %   headers and end included, in source order.
            arguments (Input)
                file (1, 1) string
                name (1, 1) string
            end
            arguments (Output)
                texts (1, :) string
            end
            statements = omal.splitStatements(fileread(file));
            blocks = omal.analyzeBlocks(statements).Blocks;
            owners = find([blocks.Kind] == "function" & [blocks.Name] == name);
            texts = strings(1, 0);
            for index = find([blocks.Kind] == "arguments" & ismember([blocks.Parent], owners))
                texts = [texts, statements(blocks(index).Open:blocks(index).Close).Text]; %#ok<AGROW>
            end
        end
    end
end

%{
Copyright (C) 2026 Nobuto Kaitoh

This file is part of omal.

omal is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 3 of the License, or
(at your option) any later version.

omal is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with omal. If not, see <https://www.gnu.org/licenses/>.
%}
