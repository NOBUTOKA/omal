classdef (Abstract, Sealed) omal
    % omal Entry points for reading MATLAB source without evaluating it.
    %   The static methods of this class are the usual starting points. Each one
    %   returns what the class named in its help returns; use those classes
    %   directly for the rest of the interface. Run "help omal.splitStatements"
    %   and so on for each contract. This class has no instances.
    %
    %   Entry points:
    %     splitStatements  Split source text into statements.
    %     tokenizeText     Split an expression or argument list into tokens.
    %     analyzeBlocks    Find the blocks that statements open and close.
    %     parseLiteral     Read a literal into its value without evaluating it.
    %     encodeLiteral    Convert a value to MATLAB literal text.
    %
    %   Example:
    %       source = join(["if x" "y = [1 2];" "end"], newline);
    %       statements = omal.splitStatements(source);
    %       [statements.Text]                            % ["if x" "y = [1 2]" "end"]
    %       blocks = omal.analyzeBlocks(statements);
    %       blocks.Blocks.Kind                           % "if"
    %       tokens = omal.tokenizeText("a(1) + b'");
    %       [value, isLiteral] = omal.parseLiteral("[1 2]")
    %       omal.encodeLiteral({"on", [1 2]})           % "{"on", [1 2]}"
    %
    %   See also omal.MatlabLexicalScanner, omal.SourceBlocks,
    %   omal.MatlabLiteralParser, omal.LiteralEncoder.

    methods (Static)
        function statements = splitStatements(source, blocks, options)
            % splitStatements Split source text into the statements MATLAB executes.
            %   statements = omal.splitStatements(source, blocks, Name=Value)
            %   calls omal.MatlabLexicalScanner.splitStatements, whose help gives
            %   the full contract.
            %
            %   Arguments:
            %     source  String scalar or character vector. MATLAB source text.
            %     blocks  String row vector, optional. Kinds of the blocks open where
            %             source starts, outermost first. Default: empty.
            %
            %   Name-value arguments:
            %     FileOmitsFunctionEnds  Logical scalar. Default: false.
            %
            %   Returns:
            %     statements  Row vector of omal.SourceStatement in source order.
            %
            %   Example:
            %       statements = omal.splitStatements("x = 1; y = 2;");
            %       [statements.Text]   % ["x = 1" "y = 2"]
            arguments (Input)
                source (1, 1) string
                blocks (1, :) string = strings(1, 0)
                options.FileOmitsFunctionEnds (1, 1) logical = false
            end
            arguments (Output)
                statements (1, :) omal.SourceStatement
            end
            statements = omal.MatlabLexicalScanner.splitStatements(source, blocks, ...
                FileOmitsFunctionEnds=options.FileOmitsFunctionEnds);
        end

        function tokens = tokenizeText(text)
            % tokenizeText Split an expression or argument list into tokens.
            %   tokens = omal.tokenizeText(text) calls
            %   omal.MatlabLexicalScanner.tokenizeText, whose help gives the full
            %   contract and the token fields.
            %
            %   Arguments:
            %     text  String scalar or character vector. MATLAB code in function
            %           syntax.
            %
            %   Returns:
            %     tokens  Scalar struct of row vectors, one element per token.
            %
            %   Example:
            %       tokens = omal.tokenizeText("x = a(1)'");
            %       tokens.Kind   % ["identifier" "=" "identifier" "(" "number" ")" "transpose"]
            arguments (Input)
                text (1, 1) string
            end
            arguments (Output)
                tokens (1, 1) struct
            end
            tokens = omal.MatlabLexicalScanner.tokenizeText(text);
        end

        function blocks = analyzeBlocks(statements)
            % analyzeBlocks Find the blocks that statements open and close.
            %   blocks = omal.analyzeBlocks(statements) calls
            %   omal.SourceBlocks.analyze, whose help gives the full contract.
            %
            %   Arguments:
            %     statements  Row vector of omal.SourceStatement in source order, as
            %                 omal.splitStatements returns them.
            %
            %   Returns:
            %     blocks  Scalar omal.SourceBlocks.
            %
            %   Example:
            %       blocks = omal.analyzeBlocks(omal.splitStatements("if x, end"));
            %       blocks.Blocks.Kind   % "if"
            arguments (Input)
                statements (1, :) omal.SourceStatement
            end
            arguments (Output)
                blocks (1, 1) omal.SourceBlocks
            end
            blocks = omal.SourceBlocks.analyze(statements);
        end

        function [value, isLiteral] = parseLiteral(text)
            % parseLiteral Read a literal into its value without evaluating it.
            %   [value, isLiteral] = omal.parseLiteral(text) calls
            %   omal.MatlabLiteralParser.parse, whose help gives the full contract.
            %
            %   Arguments:
            %     text  String scalar or character vector. MATLAB code of one
            %           literal, such as "[1 2]" or "'on'".
            %
            %   Returns:
            %     value      The value. Use it only when isLiteral is true.
            %     isLiteral  Logical scalar. Whether text is a supported literal.
            %
            %   Example:
            %       [value, isLiteral] = omal.parseLiteral("[0 10; -5 5]");
            %       [~, isLiteral] = omal.parseLiteral("[0 10] + 1")   % false
            arguments (Input)
                text (1, 1) string
            end
            arguments (Output)
                value
                isLiteral logical
            end
            [value, isLiteral] = omal.MatlabLiteralParser.parse(text);
        end

        function text = encodeLiteral(value)
            % encodeLiteral Convert a value to MATLAB literal text.
            %   text = omal.encodeLiteral(value) calls omal.LiteralEncoder.encode,
            %   whose help lists the supported values.
            %
            %   Arguments:
            %     value  Value to convert. An unsupported value raises
            %            omal:LiteralEncoder:UnsupportedValue.
            %
            %   Returns:
            %     text  String scalar. MATLAB code of the literal, quotes included.
            %
            %   Example:
            %       omal.encodeLiteral([0 10; -5 5])   % "[0 10;-5 5]"
            arguments (Input)
                value
            end
            arguments (Output)
                text (1, 1) string
            end
            text = omal.LiteralEncoder.encode(value);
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
