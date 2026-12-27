app [extensions, highlight] { pf: platform "platform/highlighter.roc" }

import pf.Syntax

## Colours for Roc. Its strings and comments end with the line (see `src/parse/tokenize.zig` in
## Roc's source), so each line can be coloured by itself. The one thing that misses is a `${...}`
## with a line break in it.
extensions : List(Str)
extensions = ["roc"]

highlight : Str -> List(Syntax.Span)
highlight = |line| code(line.to_utf8(), 0, [], [])

## The strings we are in the holes of, innermost last: how many `{` are open, and whether the
## string goes on to the end of the line, as after `\\`.
Holes : List({ depth : U64, whole : Bool })

code : List(U8), U64, Holes, List(Syntax.Span) -> List(Syntax.Span)
code = |t, i, holes, out| {
	c = at(t, i)
	next = at(t, i + 1)
	if i >= t.len() {
		out
	} else if c == '#' {
		out.append({ len: t.len() - i, tone: Comment })
	} else if c == '"' {
		whole = next == '"' and at(t, i + 2) == '"'
		n = if whole 3 else 1
		string(t, i + n, whole, holes, out.append({ len: n, tone: Text }))
	} else if c == '\\' and next == '\\' {
		string(t, i + 2, Bool.True, holes, out.append({ len: 2, tone: Text }))
	} else if c == '\'' {
		end = char_end(t, i + 1)
		code(t, end, holes, out.append({ len: end - i, tone: Text }))
	} else if is_digit(c) {
		end = number_end(t, i)
		code(t, end, holes, out.append({ len: end - i, tone: Constant }))
	} else if is_lower(c) or is_upper(c) {
		end = word_end(t, i)
		code(t, end, holes, out.append({ len: end - i, tone: word_tone(t, i, end) }))
	} else {
		match (holes, c) {
			([.. as outer, hole], '{') => code(t, i + 1, outer.append({ ..hole, depth: hole.depth + 1 }), out.append({ len: 1, tone: Plain }))
			([.. as outer, hole], '}') =>
				if hole.depth > 0 {
					code(t, i + 1, outer.append({ ..hole, depth: hole.depth - 1 }), out.append({ len: 1, tone: Plain }))
				} else {
					string(t, i + 1, hole.whole, outer, out.append({ len: 1, tone: Special }))
				}
			_ => code(t, i + 1, holes, out.append({ len: 1, tone: Plain }))
		}
	}
}

string : List(U8), U64, Bool, Holes, List(Syntax.Span) -> List(Syntax.Span)
string = |t, i, whole, holes, out| {
	c = at(t, i)
	if i >= t.len() {
		out
	} else if c == '$' and at(t, i + 1) == '{' {
		code(t, i + 2, holes.append({ depth: 0, whole }), out.append({ len: 2, tone: Special }))
	} else if c == '\\' and i + 1 < t.len() {
		string(t, i + 2, whole, holes, out.append({ len: 2, tone: Constant }))
	} else if c == '"' and !whole {
		code(t, i + 1, holes, out.append({ len: 1, tone: Text }))
	} else {
		string(t, i + 1, whole, holes, out.append({ len: 1, tone: Text }))
	}
}

word_tone : List(U8), U64, U64 -> Syntax.Tone
word_tone = |t, from, end| {
	word = Str.from_utf8_lossy(t.sublist({ start: from, len: end - from }))
	next = at(t, past_spaces(t, end))
	starts_line = past_spaces(t, 0) == from
	member = from > 0 and at(t, from - 1) == '.' and !(from > 1 and at(t, from - 2) == '.')
	if is_upper(at(t, from)) {
		if word == "True" or word == "False" Constant else Type
	} else if !member and keywords.contains(word) {
		Keyword
	} else if !member and header_words.contains(word) and (next == '"' or next == '[' or next == '{' or (starts_line and next == ':' and !defines_function(t, end))) {
		Keyword
	} else if at(t, end) == '(' or (starts_line and defines_function(t, end)) {
		Function
	} else {
		Plain
	}
}

keywords : List(Str)
keywords = ["and", "as", "break", "crash", "dbg", "else", "expect", "expect!", "exposing", "for", "for!", "if", "import", "in", "match", "or", "return", "var", "where", "while"]

## These only mean something at the top of a file, and are ordinary names after that.
header_words : List(Str)
header_words = ["app", "exposes", "hosted", "module", "package", "packages", "platform", "provides", "requires", "targets"]

## Whether what is named just before `from` is a function: `= |x| ...`, or a type with an arrow.
defines_function : List(U8), U64 -> Bool
defines_function = |t, from| {
	i = past_spaces(t, from)
	if at(t, i) == '=' at(t, past_spaces(t, i + 1)) == '|' else at(t, i) == ':' and has_arrow(t, i + 1, 0)
}

## Arrows in brackets belong to something else.
has_arrow : List(U8), U64, U64 -> Bool
has_arrow = |t, i, depth| {
	c = at(t, i)
	if i >= t.len() or c == '#' {
		Bool.False
	} else if c == '(' or c == '[' or c == '{' {
		has_arrow(t, i + 1, depth + 1)
	} else if c == ')' or c == ']' or c == '}' {
		has_arrow(t, i + 1, if depth > 0 depth - 1 else 0)
	} else if c == '>' and depth == 0 and (at(t, i - 1) == '-' or at(t, i - 1) == '=') {
		Bool.True
	} else {
		has_arrow(t, i + 1, depth)
	}
}

## The byte at `i`, or 0 past the end.
at : List(U8), U64 -> U8
at = |t, i| t.get(i) ?? 0

past_spaces : List(U8), U64 -> U64
past_spaces = |t, i| if at(t, i) == ' ' or at(t, i) == '\t' past_spaces(t, i + 1) else i

word_end : List(U8), U64 -> U64
word_end = |t, i| if in_word(at(t, i)) word_end(t, i + 1) else if at(t, i) == '!' and at(t, i + 1) != '=' i + 1 else i

number_end : List(U8), U64 -> U64
number_end = |t, i| if in_word(at(t, i)) or (at(t, i) == '.' and is_digit(at(t, i + 1))) number_end(t, i + 1) else i

char_end : List(U8), U64 -> U64
char_end = |t, i| if i >= t.len() t.len() else if at(t, i) == '\'' i + 1 else char_end(t, if at(t, i) == '\\' and i + 1 < t.len() i + 2 else i + 1)

is_lower : U8 -> Bool
is_lower = |c| (c >= 'a' and c <= 'z') or c == '_' or c >= 128

is_upper : U8 -> Bool
is_upper = |c| c >= 'A' and c <= 'Z'

is_digit : U8 -> Bool
is_digit = |c| c >= '0' and c <= '9'

in_word : U8 -> Bool
in_word = |c| is_lower(c) or is_upper(c) or is_digit(c)

## One letter for each byte, for the tests.
tones : Str -> Str
tones = |line| Str.join_with(highlight(line).map(|span| Str.repeat(match span.tone {
	Plain => "."
	Comment => "#"
	Keyword => "k"
	Text => "s"
	Constant => "c"
	Function => "f"
	Type => "t"
	Attribute => "a"
	Special => "!"
}, span.len)), "")

expect tones("run : A -> B # x") == "fff...t....t.###"
expect tones("f! = |x| x.map(2)") == "ff.........fff.c."
expect tones("x = Str.if(1.5) != 0x1F") == "....ttt.ff.ccc.....cccc"
expect tones("app [a] { pf: platform \"p\" }") == "kkk...........kkkkkkkk.sss.."
expect tones("package = app") == "............."
expect tones("x = if a.in True else 'b'") == "....kk......cccc.kkkk.sss"
expect tones("\"a\${ {b}.f(\"c\") }\\n#\" 1") == "ss!!.....f.sss..!ccss.c"
expect tones("\\\\a\"#\${1}#\\n") == "sssss!!c!scc"
expect tones("\"open") == "sssss"
