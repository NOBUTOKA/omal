# Lexical cases

This document states how MATLAB reads source text: where lines, comments, and tokens begin and end, when a statement uses command syntax, where statements end, and which blocks are open around each statement.

MATLAB publishes no complete grammar, so each rule here is inferred from what MATLAB does and is followed by the cases that show it. [ARCHITECTURE.md](../doc/ARCHITECTURE.md) describes how omal records its reading, and omal's tests check that reading against every case.

- [Reading a case](#reading-a-case)
- [How the rules interact](#how-the-rules-interact)
- [Lines and comments](#lines-and-comments)
- [Tokens in function syntax](#tokens-in-function-syntax)
- [Choosing command syntax](#choosing-command-syntax)
- [Command arguments](#command-arguments)
- [Control headers](#control-headers)
- [Blocks and context](#blocks-and-context)
- [Checking the cases in MATLAB](#checking-the-cases-in-matlab)
- [Writing a case](#writing-a-case)

## Reading a case

Each case has a name, a `matlab` block with the source, and a `json` block with the reading expected from it. The `json` block lists the members of one JSON object without the enclosing braces.

- `func` stands for any function that is not a keyword; the probe defines it to record its calls. A case that needs an ordinary variable uses another name. Some cases bind `func` itself as a variable, to tell an assignment or declaration apart from a call.
- The source is the exact text between the fences, without the line break before the closing fence. White space at the start and end of its lines is part of it.

A case is a statement case or a token case. A statement case has a `statements` field and checks how the source is split into statements.

A token case has a `tokens` or `arguments` field instead; its source is one statement, and the case checks its tokens or command arguments. A case cannot have fields of both kinds. A field that is absent is not checked.

A statement case has these fields:

| Field | Meaning |
| --- | --- |
| `statements` | The text of each statement, as `SourceStatement.Text` holds it: without comments, with a continuation read as one space, and without the terminating semicolon or comma |
| `context` | The kinds of the blocks open where the source starts, outermost first; absent at the top of a file |
| `commands` | Whether each statement uses command syntax |
| `blocks` | The blocks open before each statement, joined with `/` |
| `terminated` | Whether each statement ends with a semicolon or comma |
| `attached` | Whether each statement is a control body that touches its header |
| `given` | Statements that set the variables the case reads before it runs; omal does not read them |
| `probeFunctions` | Names the case calls as functions; the probe defines each to record its calls, as it does `func` |
| `observed` | What [probeLexicalCases](../tools/probeLexicalCases.m) observed in MATLAB: the calls to `func` and the names in `probeFunctions`, the command window output with each variable display on one line and without blank lines, the variables the case bound or changed with their values as MATLAB text, and the identifier of the error that stopped it. A source that MATLAB's code analyzer rejects is not run and records `(syntax error)`, which does not tell where MATLAB split it. A case that opens class-level blocks records the properties its class defines. |
| `fileOmitsFunctionEnds` | `true` when the source is a function file that omits the end of every function; the probe runs it as a file of its own, and omal reads it with `FileOmitsFunctionEnds=true` |
| `lineEnding` | The code units of every line break of the source: `CRLF`, `LFCR`, `CR`, `VT`, or `FF`; the source is shown with plain line breaks |

A token case has these fields, besides `given`, `probeFunctions`, and `observed` as a statement case has them:

| Field | Meaning |
| --- | --- |
| `tokens` | The `Kind` of each token, in order |
| `arguments` | The source text of each command argument, as its token spans it; the values MATLAB passes are in `observed` |

## How the rules interact

The rules in the following chapters depend on each other: reading one part of a statement often requires knowing how another part is read. They depend both on the context established so far and on the characters that follow.

- How a quote or dot is read decides where a statement ends, as in `@()'a;b'`.
- Where a statement starts decides how a quote after it is read, as in `if'('`.
- Whether a statement uses command syntax decides how the rest of it is read.
- Whether a statement may use command syntax depends on the blocks open around it, and those blocks are opened and closed by statements.

The table names the context that the source before a character establishes. The later chapters state their rules in its terms, together with the characters that each rule looks ahead to.

| What the source before has established | What it decides |
| --- | --- |
| The innermost open block | Whether a statement may use command syntax, and what `end` closes |
| Whether a statement starts here | Whether a keyword is read, and whether a quote opens text |
| Whether the statement uses command syntax | Which tokenizing rules apply to the rest of it |
| The bracket depth in function syntax | Whether a line break ends the statement, and whether white space can separate elements |
| The bracket depth in command syntax | Whether a comma ends the command, whether white space splits an argument, and whether a quote opens text |
| The previous token, and whether white space follows it | Whether a quote is a transpose or opens text, what a dot belongs to, and whether a control condition continues |
| Whether a bracket closes the parameters of an anonymous function | Whether a quote after it opens text |

Only the innermost block has been seen to matter; no case so far depends on an outer one.

## Lines and comments

This chapter covers how the source divides into lines and which text does not count as code. As a general rule, a line break ends a statement, `%` starts a comment that runs to the end of its line, `...` joins the next line to this one, and `%{` and `%}` enclose lines that MATLAB skips.

None of these rules applies inside quoted text. Whether a `%` or `...` is inside text depends on how the quotes before it were read, as [Quotes](#quotes-after-an-operand) and [Command arguments](#command-arguments) describe. The rest of this chapter assumes that the characters it discusses are outside text.

### Line endings

MATLAB ends a line at LF, CR, VT, or FF, and reads CR LF and LF CR each as one line ending: a continuation before either pair joins the next line, which two line endings would not.

Each ending is checked against what a line ending must close: a line comment, a command, a continuation, a row, or a line of a block comment.

#### crEndsCommentAndCommand

CR alone ends a line comment and a command.

```matlab
func a % c
func b
```

```json
"statements": ["func a", "func b"],
"commands": [true, true],
"lineEnding": "CR",
"observed": {"calls": ["func('a')", "func('b')"]}
```

#### vtEndsCommentAndCommand

VT ends a line comment and a command.

```matlab
func a % c
func b
```

```json
"statements": ["func a", "func b"],
"commands": [true, true],
"lineEnding": "VT",
"observed": {"calls": ["func('a')", "func('b')"]}
```

#### vtEndsContinuation

VT ends the text a continuation ignores, so the statement continues on the next line.

```matlab
func(1 + ... c
2)
```

```json
"statements": ["func(1 +  2)"],
"lineEnding": "VT",
"observed": {"calls": ["func(3)"]}
```

#### ffBreaksRow

FF inside brackets separates rows.

```matlab
func([1
2])
```

```json
"statements": ["func([12])"],
"lineEnding": "FF",
"observed": {"calls": ["func([1;2])"]}
```

#### crlfIsOneLineEnding

CR LF is one line ending, so the continuation joins the next line.

```matlab
y = 1 + ...
2;
```

```json
"statements": ["y = 1 +  2"],
"lineEnding": "CRLF",
"observed": {"variables": {"y": "3"}}
```

#### lfcrIsOneLineEnding

LF CR is one line ending, so the continuation joins the next line.

```matlab
y = 1 + ...
2;
```

```json
"statements": ["y = 1 +  2"],
"lineEnding": "LFCR",
"observed": {"variables": {"y": "3"}}
```

#### crlfBlockComment

CR LF delimits the lines of a block comment.

```matlab
%{
func x
%}
func after
```

```json
"statements": ["func after"],
"lineEnding": "CRLF",
"observed": {"calls": ["func('after')"]}
```

#### lfcrBlockComment

LF CR delimits the lines of a block comment.

```matlab
%{
func x
%}
func after
```

```json
"statements": ["func after"],
"lineEnding": "LFCR",
"observed": {"calls": ["func('after')"]}
```

#### crBlockComment

CR alone delimits the lines of a block comment.

```matlab
%{
func x
%}
func after
```

```json
"statements": ["func after"],
"lineEnding": "CR",
"observed": {"calls": ["func('after')"]}
```

#### ffBlockComment

FF delimits the lines of a block comment.

```matlab
%{
func x
%}
func after
```

```json
"statements": ["func after"],
"lineEnding": "FF",
"observed": {"calls": ["func('after')"]}
```

### Line comments and continuations

A line comment and a continuation both hide the rest of their line. They differ in what they do with the line break that follows: a comment leaves it in place, so it still ends the statement or separates rows, while a continuation removes it and reads as one space.

Where a continuation can start after a number is a question of how the number is read; see [Continuations after numbers](#continuations-after-numbers). In command syntax a continuation also ends an argument and resets the bracket depth; see [Command arguments](#command-arguments).

#### continuationInBrackets

Text after a continuation is ignored, quotes included, and the line break is not a row break.

```matlab
y = [1 ... it's
 2];
```

```json
"tokens": ["identifier", "=", "[", "number", "number", "]"],
"observed": {"variables": {"y": "[1 2]"}}
```

#### lineCommentInBrackets

A line comment hides the text after it, and its line break separates rows.

```matlab
y = [1 % x(1)
 2];
```

```json
"tokens": ["identifier", "=", "[", "number", "newline", "number", "]"],
"observed": {"variables": {"y": "[1;2]"}}
```

### Block comments

`%{` and `%}` open and close a block comment only when each is alone on its line, apart from white space. Block comments nest. A block comment hides whole lines: it runs from the start of the `%{` line through the line break that ends the `%}` line.

The line break before `%{` belongs to the preceding line, so what that line does with it decides what happens: it ends a statement, separates rows, or is removed by a continuation.

#### ownLineBlockComment

Delimiters on lines of their own hide the lines between them.

```matlab
func a
%{
func inside
%}
func after
```

```json
"statements": ["func a", "func after"],
"observed": {"calls": ["func('a')", "func('after')"]}
```

#### indentedDelimiters

White space around a delimiter does not stop it from being alone on its line.

```matlab
  %{  
func x
	%}	
func after
```

```json
"statements": ["func after"],
"observed": {"calls": ["func('after')"]}
```

#### midLineBlockOpenIsLineComment

`%{` after code is a line comment, so the next line is code.

```matlab
disp(1); %{
func next
```

```json
"statements": ["disp(1)", "func next"],
"observed": {"calls": ["func('next')"], "output": "     1"}
```

#### closeWithTextStaysInComment

`%}` followed by text does not close the comment.

```matlab
%{
%} still
func x
%}
func after
```

```json
"statements": ["func after"],
"observed": {"calls": ["func('after')"]}
```

#### nestedBlockComment

Each `%{` needs its own `%}`.

```matlab
%{
%{
func x
%}
func still
%}
func after
```

```json
"statements": ["func after"],
"observed": {"calls": ["func('after')"]}
```

#### blockCommentInsideBrackets

Inside brackets, the lines around a block comment stay separate rows.

```matlab
x = [1
%{
2
%}
3];
```

```json
"statements": ["x = [1\n3]"],
"observed": {"variables": {"x": "[1;3]"}}
```

#### blockCommentInBrackets

A `%{` after code starts a line comment. The block comment on the following lines keeps the rows around it separate.

```matlab
y = [1 %{ x
%{
fake(2)
%}
2];
```

```json
"tokens": ["identifier", "=", "[", "number", "newline", "number", "]"],
"observed": {"variables": {"y": "[1;2]"}}
```

#### continuationAcrossBlockComment

A continuation before a block comment joins the line after the comment.

```matlab
y = 1 + ...
%{
func x
%}
2;
```

```json
"statements": ["y = 1 +  2"],
"observed": {"variables": {"y": "3"}}
```

## Tokens in function syntax

As a general rule, a statement in function syntax splits into names, numbers, quoted text, and operators as in most languages, and white space only separates them.

Two characters break this rule. A single quote is a transpose or opens quoted text, and a dot is a decimal point, part of an operator, part of a continuation, or a member access.

The previous token, white space before the character, the characters after it, and whether a statement starts there decide which. A wrong decision moves the end of the statement.

White space has no token of its own, yet it still decides how the tokens combine; see [White space between tokens](#white-space-between-tokens).

### Quotes after an operand

A single quote that touches an operand or another transpose is a transpose, and a dot right before it makes the nonconjugate transpose `.'`. After white space, or after an operator that needs another operand, a quote opens text.

#### transposeAfterName

A quote right after a name transposes it rather than opening text.

```matlab
y = a';
```

```json
"given": "a = [1 2 3];",
"tokens": ["identifier", "=", "identifier", "transpose"],
"observed": {"variables": {"y": "[1;2;3]"}}
```

#### repeatedTranspose

A quote after a transpose is another transpose.

```matlab
y = a'';
```

```json
"given": "a = [1 2 3];",
"tokens": ["identifier", "=", "identifier", "transpose", "transpose"],
"observed": {"variables": {"y": "[1 2 3]"}}
```

#### dotTranspose

A dot before the quote makes the nonconjugate transpose.

```matlab
y = b.';
```

```json
"given": "b = [1i 2 3];",
"tokens": ["identifier", "=", "identifier", ".", "transpose"],
"observed": {"variables": {"y": "[0+1i;2;3]"}}
```

#### transposeAfterNumber

A number is an operand, so `.'` after its digits transposes it rather than opening text.

```matlab
y = [1.' 2];
```

```json
"tokens": ["identifier", "=", "[", "number", ".", "transpose", "number", "]"],
"observed": {"variables": {"y": "[1 2]"}}
```

#### transposesAroundOperator

A quote after a name transposes it on each side of an operator.

```matlab
y = a'+b';
```

```json
"given": "a = [1 2]; b = [3 4];",
"tokens": ["identifier", "=", "identifier", "transpose", "+", "identifier", "transpose"],
"observed": {"variables": {"y": "[4;6]"}}
```

#### textAfterSpaceInBrackets

Inside brackets, a quote after white space opens text, so the quotes do not transpose `'a'`.

```matlab
y = ['a' '('];
```

```json
"tokens": ["identifier", "=", "[", "characters", "characters", "]"],
"observed": {"variables": {"y": "'a('"}}
```

#### transposeThenTextInBrackets

The first quote touches `a` and transposes it; the next one follows white space and opens text.

```matlab
y = [a' 'b'];
```

```json
"given": "a = 'x';",
"tokens": ["identifier", "=", "[", "identifier", "transpose", "characters", "]"],
"observed": {"variables": {"y": "'xb'"}}
```

#### textAfterNameInBrackets

A quote after white space opens text even when a name comes before it.

```matlab
y = [a 'b'];
```

```json
"given": "a = 'x';",
"tokens": ["identifier", "=", "[", "identifier", "characters", "]"],
"observed": {"variables": {"y": "'xb'"}}
```

#### transposesWithoutSpaceInBrackets

Each quote touches a name and transposes it, so no text opens between the quotes.

```matlab
y = [a',b'];
```

```json
"given": "a = [1 2]; b = [3 4];",
"tokens": ["identifier", "=", "[", "identifier", "transpose", ",", "identifier", "transpose", "]"],
"observed": {"variables": {"y": "[1 3;2 4]"}}
```

### Quotes after keywords

A keyword that starts a statement is not an operand, so a quote right after it opens text; end inside an index is one.

#### quoteAfterKeywordOpensText

A keyword is not an operand, so a quote right after it opens text.

```matlab
if'(' disp a(b
end
```

```json
"statements": ["if'('", "disp a(b", "end"],
"commands": [false, true, false],
"observed": {"output": "a(b"}
```

#### quoteAfterKeywordInSameLineBody

A control body on its header's line starts a statement, so a keyword there is not an operand either.

```matlab
if true if'a;b', func(1); end; end
```

```json
"statements": ["if true", "if'a;b'", "func(1)", "end", "end"],
"commands": [false, false, false, false, false],
"observed": {"calls": ["func(1)"]}
```

#### endInIndexIsOperand

`end` inside an index is an operand, so a quote after it transposes.

```matlab
marker = 456;
a = 1; if a(end'), marker = 7; end
```

```json
"statements": ["marker = 456", "a = 1", "if a(end')", "marker = 7", "end"],
"commands": [false, false, false, false, false],
"observed": {"variables": {"a": "1", "marker": "7"}}
```

### Anonymous functions

The parameter list of an anonymous function is not an operand: a quote right after it opens text, and in a control header the body of the function follows it.

#### quoteAfterParametersOpensText

```matlab
f = @()'a;b'; func(f())
```

```json
"statements": ["f = @()'a;b'", "func(f())"],
"commands": [false, false],
"observed": {"calls": ["func('a;b')"], "variables": {"f": "@()'a;b'"}}
```

#### quoteAfterSpacedParameters

White space between `@` and the parameter list keeps it a parameter list.

```matlab
f = @ (x)'a;b'; func(f(1))
```

```json
"statements": ["f = @ (x)'a;b'", "func(f(1))"],
"commands": [false, false],
"observed": {"calls": ["func('a;b')"], "variables": {"f": "@(x)'a;b'"}}
```

#### functionBodyInHeader

A number after the parameter list is the body of the function, not the body of the loop.

```matlab
for f = @()42, func(f()); end
```

```json
"statements": ["for f = @()42", "func(f())", "end"],
"commands": [false, false, false],
"observed": {"calls": ["func(42)"], "variables": {"f": "@()42"}}
```

#### textAfterParameters

```matlab
y = @()'it''s';
```

```json
"tokens": ["identifier", "=", "@", "(", ")", "characters"],
"observed": {"variables": {"y": "@()'it''s'"}}
```

### Dots in numbers

In a number that has no decimal point or exponent yet, a dot after the digits is its decimal point, even when another dot follows. A dot that starts an element-wise operator or a transpose is not part of the number, and a dot after a decimal part or an exponent ends the number.

#### dotBeforeExponent

The dot of `1.e2` and the sign and suffix of `.5e-1i` stay in their numbers.

```matlab
y = 1.e2 + .5e-1i;
```

```json
"tokens": ["identifier", "=", "number", "+", "number"],
"observed": {"variables": {"y": "100+0.05i"}}
```

#### decimalPointBeforeDot

The first dot after `2` is its decimal point, so the second starts `.^` and the power is element-wise. Reading the first dot as part of an operator would leave `..^`, which MATLAB does not accept.

```matlab
y = 2..^[1 2];
```

```json
"tokens": ["identifier", "=", "number", ".^", "[", "number", "number", "]"],
"observed": {"variables": {"y": "[2 4]"}}
```

#### dotBeforeElementwiseDivision

The dot after `2` starts `./`, so the division is element-wise.

```matlab
y = 2./[1 4];
```

```json
"tokens": ["identifier", "=", "number", "./", "[", "number", "number", "]"],
"observed": {"variables": {"y": "[2 0.5]"}}
```

### Continuations after numbers

After the integer digits of a number, the first dot is its decimal point even when a continuation follows, so a continuation there takes four dots. After an exponent, three dots suffice.

#### continuationAfterNumberDot

Wrapped in anonymous functions, the source MATLAB keeps after removing the continuation shows the difference: `1.` keeps one dot after four dots, and `1` keeps none after a space and three dots. With three dots right after the digits, the first is the decimal point and the two left are a syntax error.

```matlab
f = @()[1....
2];
g = @()[1 ...
2];
```

```json
"statements": ["f = @()[1. 2]", "g = @()[1  2]"],
"terminated": [true, true],
"observed": {"variables": {"f": "@()[1. ,2]", "g": "@()[1,2]"}}
```

#### continuationAfterExponent

An exponent takes no decimal point, so three dots after its digits are a continuation, also after an exponent sign.

```matlab
f = @()[1e+2...
2];
```

```json
"statements": ["f = @()[1e+2 2]"],
"terminated": [true],
"observed": {"variables": {"f": "@()[1e+2,2]"}}
```

### Exponent letters

Either `e` or `d` starts the exponent of a number.

#### exponentLetterD

`d` marks an exponent as `e` does.

```matlab
y = 1d-2i;
```

```json
"tokens": ["identifier", "=", "number"],
"observed": {"variables": {"y": "0+0.01i"}}
```

### Integer literals

A hexadecimal or binary literal keeps its type suffix in either case. Without the suffix each literal would be `uint8`, which saturates at 255 and 0.

#### uppercaseIntegerSuffix

```matlab
y = 0xFFU16 * 0xFFU16;
```

```json
"tokens": ["identifier", "=", "number", "*", "number"],
"observed": {"variables": {"y": "65025"}}
```

#### signedUppercaseSuffix

```matlab
y = 0b1S8 - 2;
```

```json
"tokens": ["identifier", "=", "number", "-", "number"],
"observed": {"variables": {"y": "-1"}}
```

### White space between tokens

Inside brackets, white space before a sign and none after it makes the sign start an element. The tokens are the same either way.

#### whiteSpaceDecidesElements

```matlab
y = [1 -2, 1 - 2];
```

```json
"tokens": ["identifier", "=", "[", "number", "-", "number", ",", "number", "-", "number", "]"],
"observed": {"variables": {"y": "[1 -2 -1]"}}
```

## Choosing command syntax

[MATLAB's documentation](https://www.mathworks.com/help/matlab/matlab_prog/command-vs-function-syntax.html) gives four rules: an equals sign makes an assignment; a name followed by an opening parenthesis is a function call; white space after the name but not after an operator makes command syntax; and white space on both sides of an operator, or on neither, makes an operation.

These rules hold in the simplest cases. What follows the operator, where the equals sign stands, and which block is open also decide the syntax.

The choice depends on the text and the innermost open block, not on whether the first name is a variable; see [variableBeforeTouchingOperator](#variablebeforetouchingoperator). It is made before the end of the statement is known, because command syntax ends a statement where function syntax does not.

Directly inside a class-level block a statement never uses command syntax; see [Declaration context](#declaration-context). A body attached to its control header never does either; see [Bodies attached to their header](#bodies-attached-to-their-header).

### White space and the choice of syntax

White space after the first word and after an operator selects the syntax.

#### commandBeforeTouchingOperator

An operator after white space that touches the next token makes command syntax.

```matlab
func -1
func ./1
func ==1
```

```json
"statements": ["func -1", "func ./1", "func ==1"],
"commands": [true, true, true],
"observed": {"calls": ["func('-1')", "func('./1')", "func('==1')"]}
```

#### variableBeforeTouchingOperator

A variable as the first name does not change the choice. MATLAB reads command syntax, which it rejects for a variable, instead of the subtraction `q - 1`.

```matlab
q -1
```

```json
"given": "q = 5;",
"statements": ["q -1"],
"commands": [true],
"observed": {"error": "(syntax error)"}
```

#### expressionAroundSpacedOperator

White space on both sides of a binary operator makes function syntax.

```matlab
v - 1
v == 1
```

```json
"given": "v = 5;",
"statements": ["v - 1", "v == 1"],
"commands": [false, false],
"observed": {"output": "ans = 4\nans = logical 0", "variables": {"ans": "false"}}
```

#### commandBeforeLineEndOperator

An operator that ends the line, before a comment or not, makes command syntax.

```matlab
func +
func + % c
```

```json
"statements": ["func +", "func +"],
"commands": [true, true],
"observed": {"calls": ["func('+')", "func('+')"]}
```

#### commandBeforeDoubledOperator

`++` is not an operator, so white space on both sides still makes command syntax.

```matlab
func ++ 1
```

```json
"statements": "func ++ 1",
"commands": true,
"observed": {"calls": ["func('++', '1')"]}
```

#### commandBeforeSpacedNot

`~` is not a binary operator, so white space on both sides still makes command syntax.

```matlab
func ~ 1
```

```json
"statements": "func ~ 1",
"commands": true,
"observed": {"calls": ["func('~', '1')"]}
```

#### functionBeforeParenthesis

An opening parenthesis after white space makes function syntax.

```matlab
func (1)
```

```json
"statements": "func (1)",
"commands": false,
"observed": {"calls": ["func(1)"]}
```

#### assignmentBeforeEquals

An equals sign after white space makes an assignment, even when it touches the value.

```matlab
func =1;
```

```json
"statements": "func =1",
"commands": false,
"observed": {"variables": {"func": "1"}}
```

#### commandBeforeQuestionMark

A question mark is not an operator, so it starts a command argument.

```matlab
func ? double
```

```json
"statements": "func ? double",
"commands": true,
"observed": {"calls": ["func('?', 'double')"]}
```

#### continuedBinaryOperator

```matlab
func + ...
1
```

```json
"statements": ["func +  1"],
"commands": [false],
"observed": {"error": "MATLAB:TooManyOutputs"}
```

#### keywordIsNotCommand

A keyword before a word does not make command syntax. `global` makes `func` a variable even where it never runs, which no call could do, so `func("foo")` does not call the function.

```matlab
if false
global func
end
func("foo")
```

```json
"statements": ["if false", "global func", "end", "func(\"foo\")"],
"commands": [false, false, false, false],
"observed": {"error": "MATLAB:UndefinedFunction"}
```

### An equals sign after a member or brace

When the text after the first name and white space starts with `{`, or with a dot followed by a letter or white space, MATLAB looks ahead on the line for an equals sign. A dot that touches `(` does not start the lookahead.

An equals sign at depth zero, including either one of `==`, selects function syntax; one inside brackets or quotes does not count. In the lookahead every quote opens text, even where an expression would read a transpose.

#### assignmentAfterMember

A member reference followed by an equals sign later on the line is an assignment.

```matlab
v .a = 6;
v . ('b') = 7;
disp([v.a v.b])
```

```json
"statements": ["v .a = 6", "v . ('b') = 7", "disp([v.a v.b])"],
"commands": [false, false, false],
"observed": {"output": "     6     7", "variables": {"v": "struct"}}
```

#### assignmentAfterBrace

A brace index followed by an equals sign later on the line is an assignment.

```matlab
c {1} = 2;
disp(c{1})
```

```json
"statements": ["c {1} = 2", "disp(c{1})"],
"commands": [false, false],
"observed": {"output": "     2", "variables": {"c": "cell"}}
```

#### comparisonAfterMemberOrBrace

A double equals sign counts as an equals sign, so a member reference or brace index before it makes function syntax.

```matlab
v .foo ==1
c {1}==1
x {1''} == 8
```

```json
"given": "v.foo = 1; c = {1}; x = {8};",
"statements": ["v .foo ==1", "c {1}==1", "x {1''} == 8"],
"commands": [false, false, false],
"observed": {"output": "ans = logical 1\nans = logical 1\nans = logical 1", "variables": {"ans": "true"}}
```

#### commandWithoutEquals

Without an equals sign later on the line, a member reference after white space makes command syntax.

```matlab
func .foo < 1
```

```json
"statements": "func .foo < 1",
"commands": true,
"observed": {"calls": ["func('.foo', '<', '1')"]}
```

#### equalsInsideBrackets

An equals sign inside brackets does not count.

```matlab
func .foo(1 == 2)
```

```json
"statements": "func .foo(1 == 2)",
"commands": true,
"observed": {"calls": ["func('.foo(1 == 2)')"]}
```

#### equalsInsideQuotes

An equals sign inside single or double quotes does not count.

```matlab
func .foo 'a = 6'
func .foo "a = 6"
```

```json
"statements": ["func .foo 'a = 6'", "func .foo \"a = 6\""],
"commands": [true, true],
"observed": {"calls": ["func('.foo', 'a = 6')", "func('.foo', '\"a', '=', '6\"')"]}
```

#### commandBeforeName

The lookahead applies only before a dot or brace, so a name before an equals sign makes command syntax.

```matlab
func a = 6
```

```json
"statements": "func a = 6",
"commands": true,
"observed": {"calls": ["func('a', '=', '6')"]}
```

#### commandBeforeDynamicField

A dot that touches an opening parenthesis is not a member reference, so the line uses command syntax.

```matlab
func .('foo') = 6
```

```json
"statements": "func .('foo') = 6",
"commands": true,
"observed": {"calls": ["func('.(''foo'')', '=', '6')"]}
```

#### quoteInBraceHidesEquals

A single quote inside the brace opens text, which hides the equals sign.

```matlab
func {1'} == 8
```

```json
"statements": "func {1'} == 8",
"commands": true,
"observed": {"calls": ["func('{1''}', '==', '8')"]}
```

## Command arguments

As a general rule, the text after the first word of a command splits at white space into arguments, each passed as a character vector. MATLAB reads that text with rules unlike those of function syntax.

Brackets are counted, not paired. Every opening bracket adds one to the depth and every closing bracket subtracts one, whatever their kinds, so the depth may fall below zero. A continuation returns the depth to zero, and a double quote is an ordinary character.

Outside quoted text, the depth decides what these characters do:

| Character | At depth zero | Above zero | Below zero |
| --- | --- | --- | --- |
| White space | Separates arguments | Stays in the argument | Stays in the argument |
| `,` | Ends the command | Stays in the argument | Stays in the argument |
| `;` | Ends the command | Ends the command | Ends the command |
| `'` | Opens quoted text | Stays in the argument | Does not hide a following semicolon |
| Line break | Ends the command | Ends the command | Ends the command |

### Command arguments across lines

Command arguments do not open brackets or double-quoted text across lines.

#### commandOpenParenthesis

```matlab
disp a(b
func x
```

```json
"statements": ["disp a(b", "func x"],
"commands": [true, true],
"observed": {"calls": ["func('x')"], "output": "a(b"}
```

#### commandDoubleQuote

```matlab
disp a"b
func x
```

```json
"statements": ["disp a\"b", "func x"],
"commands": [true, true],
"observed": {"calls": ["func('x')"], "output": "a\"b"}
```

#### commandClosingBrackets

```matlab
disp ]
disp }
func .5
```

```json
"statements": ["disp ]", "disp }", "func .5"],
"commands": [true, true, true],
"observed": {"calls": ["func('.5')"], "output": "]\n}"}
```

### Quotes in command arguments

A single quote opens text in command arguments only at depth zero. Below zero, a quote does not hide the separators after it, although MATLAB leaves it out of the argument it passes.

#### textHidesSeparators

Quoted text in a command argument hides the semicolons in it, and a doubled quote stays inside it.

```matlab
func 'a;b'
func 'a''b'
```

```json
"statements": ["func 'a;b'", "func 'a''b'"],
"commands": [true, true],
"observed": {"calls": ["func('a;b')", "func('a''b')"]}
```

#### quoteAfterDotOpensText

A quote after a dot opens text in a command argument rather than transposing.

```matlab
func a.';b'
func .'a;b'
```

```json
"statements": ["func a.';b'", "func .'a;b'"],
"commands": [true, true],
"observed": {"calls": ["func('a.;b')", "func('.a;b')"]}
```

#### quoteInBracketsIsCharacter

Inside brackets, a quote in a command argument does not open text.

```matlab
func ['a' b] x
```

```json
"statements": "func ['a' b] x",
"commands": true,
"observed": {"calls": ["func('[''a'' b]', 'x')"]}
```

#### anonymousFunctionArguments

An anonymous function in a command argument is split at its white space.

```matlab
func @(x) x
```

```json
"statements": "func @(x) x",
"commands": true,
"observed": {"calls": ["func('@(x)', 'x')"]}
```

#### quotedPercentInBrackets

```matlab
func ['a%b']
```

```json
"statements": ["func ['a"],
"commands": [true],
"observed": {"calls": ["func('[''a')"]}
```

#### quoteAfterNegativeDepth

```matlab
func a)'b; func 'c'
```

```json
"statements": ["func a)'b", "func 'c'"],
"commands": [true, true],
"observed": {"calls": ["func('a)b')", "func('c')"]}
```

#### quoteAfterClosedBracket

```matlab
func [a]'b;c', disp(456)
```

```json
"statements": ["func [a]'b;c'", "disp(456)"],
"commands": [true, false],
"observed": {"calls": ["func('[a]b;c')"], "output": "   456"}
```

#### continuationResetsDepth

```matlab
func a[...
'b;c', disp(456)
func a)...
'b;c', disp(456)
```

```json
"statements": ["func a[ 'b;c'", "disp(456)", "func a) 'b;c'", "disp(456)"],
"commands": [true, false, true, false],
"observed": {"calls": ["func('a[', 'b;c')", "func('a)', 'b;c')"], "output": "   456\n   456"}
```

### Separators in command arguments

A semicolon ends a command at any depth and a comma only at depth zero.

#### semicolonEndsCommandInBrackets

A semicolon ends a command even above depth zero.

```matlab
func a(x; disp(456)
```

```json
"statements": ["func a(x", "disp(456)"],
"commands": [true, false],
"observed": {"calls": ["func('a(x')"], "output": "   456"}
```

#### commaEndsCommandAtDepthZero

A comma ends a command when the brackets before it are closed.

```matlab
func a(1,2) b, disp(456)
```

```json
"statements": ["func a(1,2) b", "disp(456)"],
"commands": [true, false],
"observed": {"calls": ["func('a(1,2)', 'b')"], "output": "   456"}
```

#### commaAfterMismatchedBracket

Any closing bracket lowers the depth, so a comma after `(x]` ends the command.

```matlab
func a(x], disp(456)
```

```json
"statements": ["func a(x]", "disp(456)"],
"commands": [true, false],
"observed": {"calls": ["func('a(x]')"], "output": "   456"}
```

#### commaAtNegativeDepth

Below depth zero, a comma does not end the command.

```matlab
func a)func, disp(456)
```

```json
"statements": "func a)func, disp(456)",
"commands": true,
"observed": {"calls": ["func('a)func, disp(456)')"]}
```

#### semicolonAtNegativeDepth

Below depth zero, a semicolon still ends the command.

```matlab
func a); disp(456)
```

```json
"statements": ["func a)", "disp(456)"],
"commands": [true, false],
"observed": {"calls": ["func('a)')"], "output": "   456"}
```

#### separatorAfterContinuation

A separator on the line after a continuation ends the command.

```matlab
func hello ...
; disp(456);
```

```json
"statements": ["func hello", "disp(456)"],
"commands": [true, false],
"terminated": [true, true],
"observed": {"calls": ["func('hello')"], "output": "   456"}
```

#### semicolonInComment

A semicolon in a comment does not terminate the statement.

```matlab
x = 1 % a;
```

```json
"statements": "x = 1",
"commands": false,
"terminated": false,
"observed": {"output": "x = 1", "variables": {"x": "1"}}
```

#### continuationJoinsArguments

A continuation in a command joins the next line as another argument.

```matlab
func a...
b
```

```json
"statements": "func a b",
"commands": true,
"observed": {"calls": ["func('a', 'b')"]}
```

#### blockOpenInCommandIsComment

`%{` after a command argument is a line comment, not the start of a block comment.

```matlab
func a %{ x
func b
```

```json
"statements": ["func a", "func b"],
"commands": [true, true],
"observed": {"calls": ["func('a')", "func('b')"]}
```

### Splitting arguments

MATLAB splits command arguments at white space at depth zero, opens quoted text only at depth zero, reads a double quote as an ordinary character, and ends an argument at a continuation.

#### bracketsKeepSpace

White space inside square brackets does not split an argument.

```matlab
func [1 2]
```

```json
"arguments": ["[1 2]"],
"observed": {"calls": ["func('[1 2]')"]}
```

#### parenthesesKeepSpace

White space inside parentheses does not split an argument; after them it does.

```matlab
func x(a b) c
```

```json
"arguments": ["x(a b)", "c"],
"observed": {"calls": ["func('x(a b)', 'c')"]}
```

#### quoteInsideWord

A quote inside a word opens text, which keeps the white space up to the next quote.

```matlab
func a'b c'd
```

```json
"arguments": ["a'b c'd"],
"observed": {"calls": ["func('ab cd')"]}
```

#### quotedTextJoinsWord

Quoted text and the characters touching it form one argument.

```matlab
func 'a b'c
```

```json
"arguments": ["'a b'c"],
"observed": {"calls": ["func('a bc')"]}
```

#### doubleQuoteIsCharacter

A double quote is an ordinary character, so white space between double quotes splits.

```matlab
func "a b"
```

```json
"arguments": ["\"a", "b\""],
"observed": {"calls": ["func('\"a', 'b\"')"]}
```

#### negativeDepthKeepsSpace

A closing bracket with no opener leaves the depth below zero, where white space does not split.

```matlab
func a) b
```

```json
"arguments": ["a) b"],
"observed": {"calls": ["func('a) b')"]}
```

#### continuationEndsArgument

A continuation ends the argument before it.

```matlab
func a ...
 b
```

```json
"arguments": ["a", "b"],
"observed": {"calls": ["func('a', 'b')"]}
```

#### continuationResetsArgumentDepth

A continuation ends the argument even above depth zero, and the depth starts again from zero.

```matlab
func [a ...
 b] c
```

```json
"arguments": ["[a ", "b] c"],
"observed": {"calls": ["func('[a ', 'b] c')"]}
```

#### mixedBracketsReturnToZero

Any closing bracket lowers the depth, whatever kind opened it, so white space after `]` splits.

```matlab
func x(a b] c
```

```json
"arguments": ["x(a b]", "c"],
"observed": {"calls": ["func('x(a b]', 'c')"]}
```

#### depthReturnsToZero

White space splits again once the brackets close, and an extra closing bracket keeps the rest together.

```matlab
func a( b) c) d
```

```json
"arguments": ["a( b)", "c) d"],
"observed": {"calls": ["func('a( b)', 'c) d')"]}
```

#### quoteInsideBrackets

Above depth zero, a quote is an ordinary character and does not open text.

```matlab
func a(' b) c
```

```json
"arguments": ["a(' b)", "c"],
"observed": {"calls": ["func('a('' b)', 'c')"]}
```

#### continuationCommentInBrackets

Text after a continuation is ignored, and the next line starts at depth zero.

```matlab
func a(b ... x
 c) d
```

```json
"arguments": ["a(b ", "c) d"],
"observed": {"calls": ["func('a(b ', 'c) d')"]}
```

#### tabSplits

A tab splits arguments as a space does.

```matlab
func a	( b
```

```json
"arguments": ["a", "( b"],
"observed": {"calls": ["func('a', '( b')"]}
```

#### emptyAndQuotedArguments

An empty quoted argument is still an argument, and an argument wholly in quotes is passed without them. The tokens span the source text; `observed` shows the values MATLAB passes.

```matlab
func '' 'a''b' z
```

```json
"arguments": ["''", "'a''b'", "z"],
"observed": {"calls": ["func('', 'a''b', 'z')"]}
```
## Control headers

As a general rule, the header of a control statement, such as the condition of `if`, ends at a separator or a line break. A body may also start on the header's line without a separator.

Where the header then ends depends on the previous token and on white space: after an operand, the next token either continues the condition or starts the body. After `catch`, it depends on whether a name stands alone; see [Exception identifiers after catch](#exception-identifiers-after-catch).

### Control bodies on the header's line

A control statement ends before a body that follows on its line without a separator.

#### sameLineBody1

```matlab
if true func a(b
end
```

```json
"statements": ["if true", "func a(b", "end"],
"commands": [false, true, false],
"observed": {"calls": ["func('a(b')"]}
```

#### sameLineBody2

```matlab
if 1 -1 func a(b
end
```

```json
"statements": ["if 1 -1", "func a(b", "end"],
"commands": [false, true, false],
"observed": {}
```

#### sameLineBody3

```matlab
for k = 1:2 func a(b
end
```

```json
"statements": ["for k = 1:2", "func a(b", "end"],
"commands": [false, true, false],
"observed": {"calls": ["func('a(b')", "func('a(b')"], "variables": {"k": "2"}}
```

#### sameLineBody4

```matlab
for (k = 1) func a(b
end
```

```json
"statements": ["for (k = 1)", "func a(b", "end"],
"commands": [false, true, false],
"observed": {"calls": ["func('a(b')"], "variables": {"k": "1"}}
```

#### sameLineBody5

```matlab
while k<1 func a(b
k = 1;
end
```

```json
"given": "k = 0;",
"statements": ["while k<1", "func a(b", "k = 1", "end"],
"commands": [false, true, false, false],
"observed": {"calls": ["func('a(b')"], "variables": {"k": "1"}}
```

#### sameLineBody6

```matlab
if s.t func a(b
end
```

```json
"given": "s.t = true;",
"statements": ["if s.t", "func a(b", "end"],
"commands": [false, true, false],
"observed": {"calls": ["func('a(b')"]}
```

#### elseifAndElseBodies

A body may follow `elseif` and its condition, or `else`, on the same line.

```matlab
if false
elseif true func a(b
else func c
end
```

```json
"statements": ["if false", "elseif true", "func a(b", "else", "func c", "end"],
"observed": {"calls": ["func('a(b')"]}
```

#### tryAndCatchBodies

A body may follow `try` on the same line, and a body that is not a name may follow `catch`.

```matlab
try func a(b
catch func c(d
end
```

```json
"statements": ["try", "func a(b", "catch", "func c(d", "end"],
"observed": {"calls": ["func('a(b')"]}
```

#### otherwiseBody

A body may follow `otherwise` on the same line.

```matlab
switch 1
otherwise func a(b
end
```

```json
"statements": ["switch 1", "otherwise", "func a(b", "end"],
"observed": {"calls": ["func('a(b')"]}
```

### Exception identifiers after catch

After `catch`, a name followed by a separator or the end of the statement is the identifier of the exception. A name followed by anything else starts the body, as a command, a call, or an assignment. A continuation between the name and what follows does not change this.

#### catchIdentifier

A name alone after `catch` is the identifier of the exception.

```matlab
try
error('x')
catch ME
end
```

```json
"probeFunctions": ["ME"],
"statements": ["try", "error('x')", "catch ME", "end"],
"observed": {"variables": {"ME": "MException"}}
```

#### catchIdentifierThenBody

A separator after the identifier starts the body.

```matlab
try
error('x')
catch ME, func a(b
end
```

```json
"probeFunctions": ["ME"],
"statements": ["try", "error('x')", "catch ME", "func a(b", "end"],
"observed": {"calls": ["func('a(b')"], "variables": {"ME": "MException"}}
```

#### catchCommand

A name after `catch` followed by more words is a command, not an identifier.

```matlab
try
error('x')
catch ME func a(b
end
```

```json
"probeFunctions": ["ME"],
"statements": ["try", "error('x')", "catch", "ME func a(b", "end"],
"observed": {"calls": ["ME('func', 'a(b')"]}
```

#### catchCallBody

A call that touches its parenthesis after `catch` is the body.

```matlab
try, error('x'), catch func(1), end
```

```json
"statements": ["try", "error('x')", "catch", "func(1)", "end"],
"observed": {"calls": ["func(1)"]}
```

#### catchSpacedCallBody

A name with a parenthesis after white space after `catch` is the body.

```matlab
try, error('x'), catch func (1), end
```

```json
"statements": ["try", "error('x')", "catch", "func (1)", "end"],
"observed": {"calls": ["func(1)"]}
```

#### catchAssignmentBody

An assignment after `catch` is the body.

```matlab
try, error('x'), catch func=1; end
```

```json
"statements": ["try", "error('x')", "catch", "func=1", "end"],
"observed": {"variables": {"func": "1"}}
```

#### catchIdentifierAcrossContinuation

A continuation after the identifier keeps it the identifier when a separator follows.

```matlab
try, error('x'), catch ME ...
, func(1), end
```

```json
"probeFunctions": ["ME"],
"statements": ["try", "error('x')", "catch ME", "func(1)", "end"],
"observed": {"calls": ["func(1)"], "variables": {"ME": "MException"}}
```

#### catchAssignmentAcrossContinuation

An equals sign after a continuation makes the name the start of an assignment body.

```matlab
try, error('x'), catch ME ...
= 32; end
```

```json
"statements": ["try", "error('x')", "catch", "ME  = 32", "end"],
"observed": {"variables": {"ME": "32"}}
```

#### catchCallAcrossContinuation

A parenthesis after a continuation makes the name the start of a call body.

```matlab
try, error('x'), catch func ...
(31), end
```

```json
"statements": ["try", "error('x')", "catch", "func  (31)", "end"],
"observed": {"calls": ["func(31)"]}
```

### Where a condition ends

After an operand and white space, the next token continues a condition or starts the body.

#### spacedIndexContinuesCondition

A parenthesis or brace after a name and white space indexes the name, so the condition continues.

```matlab
if x (1) func a(b
end
if c {1} a=1;
end
```

```json
"given": "x = 1; c = {1};",
"statements": ["if x (1)", "func a(b", "end", "if c {1}", "a=1", "end"],
"observed": {"calls": ["func('a(b')"], "variables": {"a": "1"}}
```

#### binaryOperatorContinuesCondition

A binary operator after an operand continues the condition, with or without white space after it.

```matlab
if 1 -1 func a(b
end
if 1 :3 a1=1;
end
for k = 1 :1 a2=1;
end
if x ==1 a3=1;
end
if x ~= 1 a4=1;
end
```

```json
"given": "x = 1;",
"statements": ["if 1 -1", "func a(b", "end", "if 1 :3", "a1=1", "end", "for k = 1 :1", "a2=1", "end", "if x ==1", "a3=1", "end", "if x ~= 1", "a4=1", "end"],
"observed": {"variables": {"a1": "1", "a2": "1", "a3": "1", "k": "1"}}
```

#### memberContinuesCondition

A member reference continues the condition, with or without white space around the dot.

```matlab
if x .ok, a1=1;
end
if x . ok a2=1;
end
```

```json
"given": "x.ok = true;",
"statements": ["if x .ok", "a1=1", "end", "if x . ok", "a2=1", "end"],
"observed": {"variables": {"a1": "1", "a2": "1"}}
```

#### transposeContinuesCondition

A transpose after an operand continues the condition.

```matlab
if x .' a1=1;
end
if x' a2=1;
end
```

```json
"given": "x = true;",
"statements": ["if x .'", "a1=1", "end", "if x'", "a2=1", "end"],
"observed": {"variables": {"a1": "1", "a2": "1"}}
```

#### operandStartsBody

After an operand and white space, an opening square bracket, a number, or quoted text starts the body.

```matlab
if true [a,b] = deal(1,2);
end
if true .5
end
if true 'hello'
end
if x "hello"
end
```

```json
"given": "x = true;",
"statements": ["if true", "[a,b] = deal(1,2)", "end", "if true", ".5", "end", "if true", "'hello'", "end", "if x", "\"hello\"", "end"],
"observed": {"output": "ans = 0.5000\nans = 'hello'\nans = \"hello\"", "variables": {"a": "1", "ans": "\"hello\"", "b": "2"}}
```

#### notStartsBody

After an operand and white space, a unary `~` starts the body.

```matlab
if true ~isempty([])
end
```

```json
"statements": ["if true", "~isempty([])", "end"],
"observed": {"output": "ans = logical 0", "variables": {"ans": "false"}}
```

#### handleStartsBody

After a group, number, or text, `@` starts the body.

```matlab
if (true) @sin;
end
disp(func2str(ans))
if 1 @cos;
end
disp(func2str(ans))
if 'a' @tan;
end
disp(func2str(ans))
```

```json
"statements": ["if (true)", "@sin", "end", "disp(func2str(ans))", "if 1", "@cos", "end", "disp(func2str(ans))", "if 'a'", "@tan", "end", "disp(func2str(ans))"],
"observed": {"output": "sin\ncos\ntan", "variables": {"ans": "tan"}}
```

#### shellEscapeStartsBody

After an operand and white space, `!` starts the body as a shell escape. Running the case runs `echo y` in the shell.

```matlab
if x !echo y
end
```

```json
"given": "x = true;",
"statements": ["if x", "!echo y", "end"],
"observed": {"output": "y "}
```

#### superclassCallCondition

After a name, `@` continues the condition as a call to a superclass method. MATLAB accepts the class, which it would not if the body started at `@`.

```matlab
classdef SuperCallCase < handle
methods
function delete(obj)
if delete@handle(obj), v=7; end
end
end
end
```

```json
"statements": ["classdef SuperCallCase < handle", "methods", "function delete(obj)", "if delete@handle(obj)", "v=7", "end", "end", "end", "end"],
"observed": {}
```

### Indexes and groups in conditions

An index into a name, a dynamic field, or an index continues the condition; after a group, only operators and transposes do.

#### indexContinuesCondition

An index into a name, a dynamic field, or an index continues the condition, with or without white space.

```matlab
if s.(f)(2), m1 = 7; end
if c{1}(2), m2 = 7; end
if c{1} (2), m3 = 7; end
```

```json
"given": "f = \"g\"; s.g = [0 1]; c = {[0 1]};",
"statements": ["if s.(f)(2)", "m1 = 7", "end", "if c{1}(2)", "m2 = 7", "end", "if c{1} (2)", "m3 = 7", "end"],
"commands": [false, false, false, false, false, false, false, false, false],
"observed": {"variables": {"m1": "7", "m2": "7", "m3": "7"}}
```

#### transposeAfterGroup

After a group, a transpose continues the condition and a name starts the body.

```matlab
if (x) .' disp a(b
end
```

```json
"given": "x = true;",
"statements": ["if (x) .'", "disp a(b", "end"],
"commands": [false, true, false],
"observed": {"output": "a(b"}
```

### Bodies attached to their header

A body may start without white space; it is then attached and reads no command syntax, but keywords as usual.

#### bodyAttachedAfterBracket

A body may start right after the closing bracket of its condition.

```matlab
if(true)app.Button = 2;
end
if x(1)y1=4; end
if c{1}y2=4; end
```

```json
"given": "x = 1; c = {1};",
"statements": ["if(true)", "app.Button = 2", "end", "if x(1)", "y1=4", "end", "if c{1}", "y2=4", "end"],
"commands": [false, false, false, false, false, false, false, false, false],
"attached": [false, true, false, false, true, false, false, true, false],
"observed": {"variables": {"app": "struct", "y1": "4", "y2": "4"}}
```

#### bodyAttachedAfterNumber

A second decimal point ends a number, and the rest is the body.

```matlab
if 1.2.3, end
```

```json
"statements": ["if 1.2", ".3", "end"],
"commands": [false, false, false],
"attached": [false, true, false],
"observed": {"output": "ans = 0.3000", "variables": {"ans": "0.3"}}
```

#### attachedBodyReadsNoCommand

A body attached to its header does not use command syntax.

```matlab
if(true)x -1; end
if(true)if(true)x -1; end; end
```

```json
"given": "x = 1;",
"statements": ["if(true)", "x -1", "end", "if(true)", "if(true)", "x -1", "end", "end"],
"commands": [false, false, false, false, false, false, false, false],
"attached": [false, true, false, false, true, true, false, false],
"observed": {"variables": {"ans": "0"}}
```

#### attachedBodyReadsKeyword

A body attached to its header still starts with a keyword.

```matlab
if(true)global z; y=4; end
```

```json
"statements": ["if(true)", "global z", "y=4", "end"],
"commands": [false, false, false, false],
"attached": [false, true, false, false],
"observed": {"variables": {"y": "4", "z": "[]"}}
```

#### continuationAfterAttachedHeader

A continuation right after the header is white space, so the body on the next line is not attached and may use command syntax.

```matlab
if(true)...
func a(b
end
```

```json
"statements": ["if(true)", "func a(b", "end"],
"commands": [false, true, false],
"attached": [false, false, false],
"terminated": [false, false, false],
"observed": {"calls": ["func('a(b')"]}
```

### switch and case

A switch value ends before `case` or `otherwise`. A case value ends at a separator or a line break.

#### switchValueEndsBeforeCase

A switch value ends before `case` or `otherwise` on its line.

```matlab
switch 1 case 1, a1=1; end
switch 1 otherwise a2=1; end
```

```json
"statements": ["switch 1", "case 1", "a1=1", "end", "switch 1", "otherwise", "a2=1", "end"],
"observed": {"variables": {"a1": "1", "a2": "1"}}
```

#### headerBracketComment

```matlab
if all([a % note
b]) disp(11), end
switch [a % note
] case 1, end
while [w % note
] disp(14), w = 0; end
```

```json
"given": "a = 1; b = 1; w = 1;",
"statements": ["if all([a \nb])", "disp(11)", "end", "switch [a \n]", "case 1", "end", "while [w \n]", "disp(14)", "w = 0", "end"],
"observed": {"output": "    11\n    14", "variables": {"w": "0"}}
```

## Blocks and context

Control statements, functions, and class-level keywords open blocks, and `end` closes the innermost one.

The innermost open block decides how the next statement is read: directly inside a class-level block a statement never uses command syntax, and whether a word such as `arguments` opens a block depends on the blocks around it. Because the statements that open and close blocks are read under these rules, blocks are tracked while statements are read, not before.

### Declaration context

Declarations never use command syntax, so the blocks open where reading starts matter.

#### declarationContext

```matlab
Value double = [1
2]
```

```json
"statements": ["Value double = [1\n2]"],
"context": ["classdef", "properties"],
"commands": [false],
"observed": {"output": "Value = [1;2]"}
```

#### executableContext

Outside declarations, similar text is a command, which ends at the line break although a bracket is open.

```matlab
Value double = [1
disp 2]
```

```json
"probeFunctions": ["Value"],
"statements": ["Value double = [1", "disp 2]"],
"commands": [true, true],
"observed": {"calls": ["Value('double', '=', '[1')"], "output": "2]"}
```

### Class blocks

Blocks open by keyword and context; arguments blocks open only before other statements.

#### classBlocks

```matlab
classdef C
properties
A
end
methods
function f(app)
arguments
app
end
arguments (Output)
end
disp a(b
properties x
arguments
end
end
end
```

```json
"statements": ["classdef C", "properties", "A", "end", "methods", "function f(app)", "arguments", "app", "end", "arguments (Output)", "end", "disp a(b", "properties x", "arguments", "end", "end", "end"],
"commands": [false, false, false, false, false, false, false, false, false, false, false, true, true, false, false, false, false],
"blocks": ["", "classdef", "classdef/properties", "classdef/properties", "classdef", "classdef/methods", "classdef/methods/function", "classdef/methods/function/arguments", "classdef/methods/function/arguments", "classdef/methods/function", "classdef/methods/function/arguments", "classdef/methods/function", "classdef/methods/function-body", "classdef/methods/function-body", "classdef/methods/function-body", "classdef/methods", "classdef"],
"observed": {"output": "A"}
```

### Functions without end

A function file may omit the end of every one of its functions. A function statement then ends the function before it, and the last function ends with the file; control blocks inside still end with end.

#### functionsWithoutEnd

```matlab
function main
func a
helper
function helper
if true
func b
end
```

```json
"statements": ["function main", "func a", "helper", "function helper", "if true", "func b", "end"],
"blocks": ["", "function", "function-body", "", "function", "function-body/if", "function-body/if"],
"fileOmitsFunctionEnds": true,
"observed": {"calls": ["func('a')", "func('b')"]}
```

### Keywords in command arguments

A keyword after the first word of a command is an argument, so it neither opens nor closes a block.

#### keywordArgumentClosesNothing

A keyword that is a command argument does not close the block around it.

```matlab
if true
disp end
end
```

```json
"statements": ["if true", "disp end", "end"],
"commands": [false, true, false],
"blocks": ["", "if", "if"],
"observed": {"output": "end"}
```

## Checking the cases in MATLAB

[probeLexicalCases](../tools/probeLexicalCases.m) checks every case in MATLAB, with `func` defined to record its arguments, and compares what happens with the `observed` field of the case. Run it when a new MATLAB release is supported. It executes the sources of this file, and one case runs `echo` in the shell.

## Writing a case

- A case shows one behavior, and its section says which behavior.
- A case must tell MATLAB's reading apart from the readings it could be mistaken for. For example, a transpose is shown on a value whose transpose has another size.
