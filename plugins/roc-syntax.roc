app [extensions, highlight, parts] { pf: platform "platform/language.roc" }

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
		n = if (whole) 3 else 1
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
		if (word == "True" or word == "False") Constant else Type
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
	if (at(t, i) == '=') at(t, past_spaces(t, i + 1)) == '|' else at(t, i) == ':' and has_arrow(t, i + 1, 0)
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
		has_arrow(t, i + 1, if (depth > 0) depth - 1 else 0)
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
past_spaces = |t, i| if (at(t, i) == ' ' or at(t, i) == '\t') past_spaces(t, i + 1) else i

word_end : List(U8), U64 -> U64
word_end = |t, i| if (in_word(at(t, i))) word_end(t, i + 1) else if (at(t, i) == '!' and at(t, i + 1) != '=') i + 1 else i

number_end : List(U8), U64 -> U64
number_end = |t, i| if (in_word(at(t, i)) or (at(t, i) == '.' and is_digit(at(t, i + 1)))) number_end(t, i + 1) else i

char_end : List(U8), U64 -> U64
char_end = |t, i| if (i >= t.len()) t.len() else if (at(t, i) == '\'') i + 1 else char_end(t, if (at(t, i) == '\\' and i + 1 < t.len()) i + 2 else i + 1)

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
tones = |line| Str.join_with(
	highlight(line).map(
		|span| Str.repeat(
			match span.tone {
				Plain => "."
				Comment => "#"
				Keyword => "k"
				Text => "s"
				Constant => "c"
				Function => "f"
				Type => "t"
				Attribute => "a"
				Special => "!"
			},
			span.len,
		),
	),
	"",
)

expect tones("run : A -> B # x") == "fff...t....t.###"
expect tones("f! = |x| x.map(2)") == "ff.........fff.c."
expect tones("x = Str.if(1.5) != 0x1F") == "....ttt.ff.ccc.....cccc"
expect tones("app [a] { pf: platform \"p\" }") == "kkk...........kkkkkkkk.sss.."
expect tones("package = app") == "............."
expect tones("x = if a.in True else 'b'") == "....kk......cccc.kkkk.sss"
expect tones("\"a\${ {b}.f(\"c\") }\\n#\" 1") == "ss!!.....f.sss..!ccss.c"
expect tones("\\\\a\"#\${1}#\\n") == "sssss!!c!scc"
expect tones("\"open") == "sssss"

## What a Roc file consists of, for selecting by syntax. This follows `src/parse/Parser.zig` in Roc's source, but it never
## gives up: brackets are paired first, so a mistake inside some only makes a difference there.
parts : Str -> List(Syntax.Part)
parts = |text| {
	bytes = text.to_utf8()
	read = tokens(bytes)
	c = { t: read.t, ends: pair_up(read.t), bytes, guard: Bool.False }
	var $found = items(c, read.t.len(), Statements, header(c, { i: 0, out: Found.Nothing })).out
	var $out = read.out
	var $going = Bool.True
	while $going {
		match $found {
			Also({ part, before }) => {
				$out = $out.append(part)
				$found = before
			}
			Nothing => {
				$going = Bool.False
			}
		}
	}
	$out
}

## `Name` starts with a small letter, `Big` with a capital. `Unary` is a `-` or `!` in front of something, `Op` any
## operator between two things, and `Define` is `:=` or `::`.
Kind : [
	End,
	Name,
	Big,
	Number,
	Text,
	Quote,
	Line,
	Unquote,
	Hole,
	Round,
	Square,
	Curly,
	CloseRound,
	CloseSquare,
	CloseCurly,
	Dot,
	DotName,
	DotBig,
	DotNumber,
	Dots,
	Comma,
	Colon,
	Define,
	Assign,
	Bar,
	Arrow,
	Pipe,
	Op,
	Unary,
	Question,
	If,
	Else,
	Match,
	For,
	In,
	While,
	Var,
	Before,
	Break,
	Import,
	Exposing,
	As,
	Where,
	Other,
]

## `left` is how strongly an operator binds, `spaced` whether there's space before it, and `fresh` whether it's the first
## on its line. `top` ones are, and right at the start of it.
Token : { kind : Kind, from : U64, to : U64, left : U8, spaced : Bool, fresh : Bool, top : Bool }

## `ends` has for each opening bracket where what's in it ends.
Code : { t : List(Token), ends : List(U64), bytes : List(U8), guard : Bool }

## The token we're at, and the parts so far.
State : { i : U64, out : Found }

## Parts, the last one first. Adding to a `List` that something else still has copies all of it, and this never does.
Found := [Nothing, Also({ part : Syntax.Part, before : Found })]

## What there can be in brackets.
Inside : [Statements, Branches, Exprs, Args, Entries, Fields, Patterns, PatternFields, Types, TypeFields]

tokens : List(U8) -> { t : List(Token), out : List(Syntax.Part) }
tokens = |b| {
	var $t = []
	var $out = []
	var $i = 0
	var $spaced = Bool.True
	var $fresh = Bool.True
	# The strings we're in the holes of, as in `code`.
	var $holes = []
	# Whether we're in a string, and one that goes on to the end of the line.
	var $in = Outside
	# Where that string starts.
	var $text = 0
	# The comments with nothing between them so far.
	var $comments = { from: 0, to: 0 }
	while $i < b.len() or $in != Outside {
		x = at(b, $i)
		if $in != Outside {
			whole = $in == Whole
			end = text_end(b, $i, whole)
			if end > $i {
				$t = $t.append({ kind: Text, from: $i, to: end, left: 0, spaced: Bool.False, fresh: Bool.False, top: Bool.False })
				$out = $out.append({ from: $i, to: end, is: Named })
			}
			if at(b, end) == '$' and end < b.len() {
				$t = $t.append({ kind: Hole, from: end, to: end + 2, left: 0, spaced: Bool.False, fresh: Bool.False, top: Bool.False })
				$out = $out.append({ from: end, to: end + 2, is: Mark })
				$holes = $holes.append({ depth: 0, whole, from: end, text: $text })
				$i = end + 2
			} else {
				to = if (!whole and at(b, end) == '"') end + 1 else end
				$t = $t.append({ kind: Unquote, from: end, to, left: 0, spaced: Bool.False, fresh: Bool.False, top: Bool.False })
				$out = if (to > end) $out.append({ from: end, to, is: Mark }) else $out
				$out = $out.append({ from: $text, to, is: Text })
				$i = to
			}
			$in = Outside
			$spaced = Bool.False
			$fresh = Bool.False
		} else if x == '\n' {
			$i = $i + 1
			$spaced = Bool.True
			$fresh = Bool.True
		} else if x == ' ' or x == '\t' or x == '\r' {
			$i = $i + 1
			$spaced = Bool.True
		} else if x == '#' {
			end = line_end(b, $i)
			$out = $out.append({ from: $i, to: end, is: Named }).append({ from: $i, to: end, is: Text }).append({ from: $i, to: end, is: Inside(Comment) })
			$comments = { from: if ($comments.to > 0) $comments.from else $i, to: end }
			$i = end
			$spaced = Bool.True
		} else {
			if $comments.to > 0 {
				$out = $out.append({ from: $comments.from, to: $comments.to, is: All(Comment) })
				$comments = { from: 0, to: 0 }
			}
			ends_hole = x == '}' and (
				match $holes {
					[.., hole] => hole.depth == 0
					_ => Bool.False
				}
			)
			found = token_at(
				b,
				$i,
				$spaced,
				match $t {
					[.., last] => last.kind
					_ => End
				},
			)
			end = $i + found.len
			$t = $t.append({ kind: found.kind, from: $i, to: end, left: found.left, spaced: $spaced, fresh: $fresh, top: $fresh and ($i == 0 or at(b, $i - 1) == '\n') })
			is = if (found.kind == Name or found.kind == Big or found.kind == Number) Named else Mark
			$out = if found.kind == DotName or found.kind == DotBig or found.kind == DotNumber {
				dot = if (at(b, $i + 1) == '?') 2 else 1
				$out.append({ from: $i, to: $i + dot, is: Mark }).append({ from: $i + dot, to: end, is: Named })
			} else {
				$out.append({ from: $i, to: end, is })
			}
			if x == '\'' {
				$out = $out.append({ from: $i, to: end, is: Text })
			}
			if ends_hole {
				match $holes {
					[.., hole] => {
						$out = $out.append({ from: hole.from, to: end, is: Code })
						$text = hole.text
					}
					_ => {}
				}
				$in = match $holes {
					[.., hole] => if (hole.whole) Whole else Quoted
					_ => Outside
				}
				$holes = $holes.drop_last(1)
			} else if x == '{' or x == '}' {
				$holes = match $holes {
					[.. as outer, hole] => outer.append({ ..hole, depth: if (x == '{') hole.depth + 1 else hole.depth - 1 })
					_ => $holes
				}
			} else if found.kind == Quote {
				$text = $i
				$in = Quoted
			} else if found.kind == Line {
				$text = $i
				$in = Whole
			}
			$i = end
			$spaced = Bool.False
			$fresh = Bool.False
		}
	}
	if $comments.to > 0 {
		$out = $out.append({ from: $comments.from, to: $comments.to, is: All(Comment) })
	}
	{ t: $t, out: $out }
}

## Where the text at `i` in a string ends: at a hole, at the closing quote or with the line.
text_end : List(U8), U64, Bool -> U64
text_end = |b, i, whole| {
	x = at(b, i)
	if i >= b.len() or x == '\n' or (x == '"' and !whole) or (x == '$' and at(b, i + 1) == '{') {
		i
	} else {
		text_end(b, if (x == '\\' and !whole and i + 1 < b.len() and at(b, i + 1) != '\n') i + 2 else i + 1, whole)
	}
}

line_end : List(U8), U64 -> U64
line_end = |b, i| if (i >= b.len() or at(b, i) == '\n') i else line_end(b, i + 1)

token_at : List(U8), U64, Bool, Kind -> { kind : Kind, len : U64, left : U8 }
token_at = |b, i, spaced, before| {
	x = at(b, i)
	y = at(b, i + 1)
	z = at(b, i + 2)
	one = |kind| { kind, len: 1, left: 0 }
	two = |kind| { kind, len: 2, left: 0 }
	op = |len, left| { kind: Op, len, left }
	if is_lower(x) or (x == '$' and is_lower(y)) {
		end = word_end(b, i + 1)
		word(Str.from_utf8_lossy(b.sublist({ start: i, len: end - i })), end - i)
	} else if is_upper(x) {
		{ kind: Big, len: word_end(b, i) - i, left: 0 }
	} else if is_digit(x) {
		{ kind: Number, len: number_end(b, i) - i, left: 0 }
	} else {
		match x {
			'"' => if (y == '"' and z == '"') { kind: Line, len: 3, left: 0 } else one(Quote)
			'\\' => if (y == '\\') two(Line) else one(Other)
			'\'' => { kind: Number, len: char_end(b, i + 1) - i, left: 0 }
			'(' => one(Round)
			'[' => one(Square)
			'{' => one(Curly)
			')' => one(CloseRound)
			']' => one(CloseSquare)
			'}' => one(CloseCurly)
			',' => one(Comma)
			':' => if (y == '=' or y == ':') two(Define) else one(Colon)
			'=' => if (y == '=') op(2, 17) else if (y == '>') two(Arrow) else one(Assign)
			'|' => if (y == '>') two(Pipe) else one(Bar)
			'-' => {
				goes_on = !spaced and [Name, Big, Number, Unquote, CloseRound, CloseSquare, CloseCurly, DotName, DotBig, DotNumber, Question].contains(before)
				if (y == '>') two(Arrow) else if (goes_on or [' ', '\t', '\n', '\r', '#'].contains(y)) op(1, 22) else if (is_digit(y)) { kind: Number, len: number_end(b, i + 1) - i, left: 0 } else one(Unary)
			}
			'!' => if (y == '=') op(2, 15) else one(Unary)
			'+' => op(1, 22)
			'*' => op(1, 32)
			'%' => op(1, 32)
			'/' => op(if (y == '/') 2 else 1, 32)
			'<' => if (y == '=') op(2, 9) else op(1, 13)
			'>' => if (y == '=') op(2, 7) else op(1, 11)
			'?' => if (y == '?') op(2, 20) else if (spaced) op(1, 18) else one(Question)
			'.' =>
				if y == '.' {
					if (z == '<' or z == '=') op(3, 2) else { kind: Dots, len: if (z == '.') 3 else 2, left: 0 }
				} else if is_lower(y) or y == '$' {
					{ kind: DotName, len: word_end(b, i + 2) - i, left: 0 }
				} else if y == '?' and is_lower(z) {
					{ kind: DotName, len: word_end(b, i + 2) - i, left: 0 }
				} else if is_upper(y) {
					{ kind: DotBig, len: word_end(b, i + 1) - i, left: 0 }
				} else if is_digit(y) {
					{ kind: DotNumber, len: digits_end(b, i + 1) - i, left: 0 }
				} else {
					one(Dot)
				}
			_ => one(Other)
		}
	}
}

digits_end : List(U8), U64 -> U64
digits_end = |b, i| if (is_digit(at(b, i))) digits_end(b, i + 1) else i

word : Str, U64 -> { kind : Kind, len : U64, left : U8 }
word = |name, len| match name {
	"and" => { kind: Op, len, left: 6 }
	"or" => { kind: Op, len, left: 4 }
	"if" => { kind: If, len, left: 0 }
	"else" => { kind: Else, len, left: 0 }
	"match" => { kind: Match, len, left: 0 }
	"for" => { kind: For, len, left: 0 }
	"for!" => { kind: For, len, left: 0 }
	"in" => { kind: In, len, left: 0 }
	"while" => { kind: While, len, left: 0 }
	"var" => { kind: Var, len, left: 0 }
	"return" => { kind: Before, len, left: 0 }
	"crash" => { kind: Before, len, left: 0 }
	"dbg" => { kind: Before, len, left: 0 }
	"expect" => { kind: Before, len, left: 0 }
	"expect!" => { kind: Before, len, left: 0 }
	"break" => { kind: Break, len, left: 0 }
	"import" => { kind: Import, len, left: 0 }
	"exposing" => { kind: Exposing, len, left: 0 }
	"as" => { kind: As, len, left: 0 }
	"where" => { kind: Where, len, left: 0 }
	_ => { kind: Name, len, left: 0 }
}

## For each opening bracket, where the closing one is. Without one, it goes on to a closing bracket of another kind that
## belongs further out, or else to the next definition that starts right at the start of a line.
pair_up : List(Token) -> List(U64)
pair_up = |t| {
	var $ends = List.repeat(0, t.len())
	var $open = []
	var $i = 0
	for x in t {
		if x.kind == Round or x.kind == Square or x.kind == Curly or x.kind == Hole {
			$open = $open.append({ i: $i, kind: if (x.kind == Hole) Curly else x.kind })
		} else if x.kind == CloseRound or x.kind == CloseSquare or x.kind == CloseCurly {
			wanted = if (x.kind == CloseRound) Round else if (x.kind == CloseSquare) Square else Curly
			if $open.any(|o| o.kind == wanted) {
				var $looking = Bool.True
				while $looking {
					match $open {
						[.. as outer, last] => {
							$ends = $ends.set(last.i, $i) ?? $ends
							$open = outer
							$looking = last.kind != wanted
						}
						_ => {
							$looking = Bool.False
						}
					}
				}
			}
		}
		$i = $i + 1
	}
	# The innermost first, so that none ends in the middle of others that are in it.
	while !$open.is_empty() {
		match $open {
			[.. as outer, last] => {
				$ends = $ends.set(last.i, next_top(t, $ends, last.i + 1)) ?? $ends
				$open = outer
			}
			_ => {}
		}
	}
	$ends
}

## Where the next definition is that starts a line and isn't in brackets.
next_top : List(Token), List(U64), U64 -> U64
next_top = |t, ends, i| match t.get(i) {
	Ok(x) => {
		after = match t.get(i + 1) {
			Ok(y) => y.kind
			Err(_) => End
		}
		if x.top and (x.kind == Name or x.kind == Big) and (after == Colon or after == Assign or after == Define) {
			i
		} else {
			end = ends.get(i) ?? 0
			next_top(t, ends, if (end > i) end else i + 1)
		}
	}
	Err(_) => i
}

kind : Code, U64, U64 -> Kind
kind = |c, hi, i| if (i >= hi) End else match c.t.get(i) {
	Ok(x) => x.kind
	Err(_) => End
}

spaced : Code, U64 -> Bool
spaced = |c, i| match c.t.get(i) {
	Ok(x) => x.spaced
	Err(_) => Bool.True
}

step : State -> State
step = |s| { ..s, i: s.i + 1 }

## Makes one part of everything from the token `start` up to where we are.
whole : Code, State, U64 -> State
whole = |c, s, start| mark(c, s, start, Named)

mark : Code, State, U64, Syntax.Is -> State
mark = |c, s, start, is| if (s.i <= start) s else match (c.t.get(start), c.t.get(s.i - 1)) {
	(Ok(a), Ok(z)) => { ..s, out: Found.Also({ part: { from: a.from, to: z.to, is }, before: s.out }) }
	_ => s
}

## What's in the brackets that open here, and those.
group : Code, State, Inside -> State
group = |c, s, inside| {
	from = s.i
	whole(c, group_parts(c, s, inside), from)
}

## The brackets of a call, without making a part of them.
group_parts : Code, State, Inside -> State
group_parts = |c, s, inside| {
	end = c.ends.get(s.i) ?? s.i
	after = past_group(c, s.i)
	{ ..items(c, end, inside, step(s)), i: after }
}

## Everything up to `hi`. What can't be read is passed over, one token at a time.
items : Code, U64, Inside, State -> State
items = |c, hi, inside, start| {
	var $s = start
	while $s.i < hi {
		before = $s.i
		if kind(c, hi, before) != Comma {
			$s = match inside {
				Statements => statement(c, hi, $s)
				Branches => branch(c, hi, $s)
				Exprs => item(c, hi, $s)
				Args => argument(c, hi, item(c, hi, $s), before)
				Entries => mark(c, item(c, hi, $s), before, All(Entry))
				Fields => mark(c, field(c, hi, $s), before, All(Entry))
				Patterns => pattern(c, hi, $s, Bool.True)
				PatternFields => pattern_field(c, hi, $s)
				Types => type(c, hi, $s, Bool.False)
				TypeFields => type_field(c, hi, $s)
			}
		}
		if $s.i == before {
			$s = step($s)
		}
	}
	{ ..$s, i: hi }
}

## Marks an argument, which started at the token `from`.
argument : Code, U64, State, U64 -> State
argument = |c, hi, s, from| if (s.i <= from) s else {
	inside = mark(c, s, from, Inside(Argument))
	i = inside.i
	{ ..mark(c, if (kind(c, hi, i) == Comma) step(inside) else inside, from, All(Argument)), i }
}

## `app [main!] { pf: platform "..." }` and the like, if that's how the file starts.
header : Code, State -> State
header = |c, start| {
	from = start.i
	hi = c.t.len()
	var $s = start
	var $going = is_header_word(c, 0) and kind(c, hi, 1) != Assign and kind(c, hi, 1) != Colon
	while $going {
		k = kind(c, hi, $s.i)
		if is_header_word(c, $s.i) {
			$s = step($s)
			if kind(c, hi, $s.i) == Colon {
				$s = step($s)
			}
		} else if k == Quote {
			$s = quoted(c, hi, $s)
		} else if k == Square or (k == Curly and kind(c, hi, past_group(c, $s.i)) != Assign) {
			$s = group(c, $s, TypeFields)
		} else {
			$going = Bool.False
		}
	}
	whole(c, $s, from)
}

text_of : Code, U64 -> Str
text_of = |c, i| match c.t.get(i) {
	Ok(x) => Str.from_utf8_lossy(c.bytes.sublist({ start: x.from, len: x.to - x.from }))
	Err(_) => ""
}

is_header_word : Code, U64 -> Bool
is_header_word = |c, i| kind(c, c.t.len(), i) == Name and header_words.contains(text_of(c, i))

statement : Code, U64, State -> State
statement = |c, hi, s| {
	from = s.i
	next = kind(c, hi, from + 1)
	match kind(c, hi, from) {
		Import => imported(c, hi, s)
		Var => defined(c, hi, step(s), from, from)
		Name => if next == Assign {
			defined(c, hi, s, from, from)
		} else if next == Colon {
			typed = whole(c, definition(c, hi, s), from)
			i = typed.i
			# Its type belongs to a function.
			if (kind(c, hi, i) == Name and kind(c, hi, i + 1) == Assign and text_of(c, i) == text_of(c, from)) defined(c, hi, typed, i, from) else typed
		} else if next == DotBig and is_alias(c, hi, from) {
			# `a.Name : where [...]`
			whole(c, type_after(c, hi, step(type_one(c, hi, s))), from)
		} else {
			expr(c, hi, s, 0)
		}
		Big => {
			end = chain_end(c, hi, from)
			opening = if (kind(c, hi, end) == Dot and (kind(c, hi, end + 1) == Round or kind(c, hi, end + 1) == Curly)) end + 1 else end
			after = if (opening > end or (kind(c, hi, end) == Round and !spaced(c, end))) past_group(c, opening) else end
			k = kind(c, hi, after)
			if opening == end and (k == Colon or k == Define) {
				# Its parameters are like a type's.
				typed = type_after(c, hi, { ..type_one(c, hi, s), i: after + 1 })
				block = if (kind(c, hi, typed.i) == Dot and kind(c, hi, typed.i + 1) == Curly) group(c, step(typed), Statements) else typed
				mark(c, mark(c, whole(c, block, from), from, All(Type)), after + 1, Inside(Type))
			} else if k == Assign {
				destructured(c, hi, s)
			} else {
				expr(c, hi, s, 0)
			}
		}
		Curly | Round | Square => if (kind(c, hi, past_group(c, from)) == Assign) destructured(c, hi, s) else expr(c, hi, s, 0)
		_ => expr(c, hi, s, 0)
	}
}

is_alias : Code, U64, U64 -> Bool
is_alias = |c, hi, i| {
	end = chain_end(c, hi, i)
	kind(c, hi, if (kind(c, hi, end) == Round) past_group(c, end) else end) == Colon
}

## The token after the brackets that open at `i`. Without a closing one, that's where what's in them ends.
past_group : Code, U64 -> U64
past_group = |c, i| {
	all = c.t.len()
	end = c.ends.get(i) ?? i
	wanted = match kind(c, all, i) {
		Round => CloseRound
		Square => CloseSquare
		_ => CloseCurly
	}
	if (kind(c, all, end) == wanted) end + 1 else end
}

destructured : Code, U64, State -> State
destructured = |c, hi, s| {
	from = s.i
	left = pattern(c, hi, s, Bool.False)
	whole(c, if (kind(c, hi, left.i) == Assign) expr(c, hi, step(left), 0) else left, from)
}

## `name = value`, where the whole part starts at `from`, and if it's a function all of that at `start`.
defined : Code, U64, State, U64, U64 -> State
defined = |c, hi, s, from, start| {
	is_function = kind(c, hi, s.i + 1) == Assign and kind(c, hi, s.i + 2) == Bar
	done = whole(c, definition(c, hi, s), from)
	if (is_function) mark(c, done, start, All(Function)) else done
}

## `name : Type`, `name = value`, or just the name.
definition : Code, U64, State -> State
definition = |c, hi, s| {
	from = s.i
	match kind(c, hi, from + 1) {
		Colon => type_after(c, hi, { ..s, i: from + 2 })
		Assign => expr(c, hi, { ..s, i: from + 2 }, 0)
		_ => step(s)
	}
}

imported : Code, U64, State -> State
imported = |c, hi, start| {
	from = start.i
	var $s = step(start)
	var $going = Bool.True
	while $going {
		k = kind(c, hi, $s.i)
		fresh = match c.t.get($s.i) {
			Ok(x) => x.fresh
			Err(_) => Bool.True
		}
		if k == As or k == Exposing {
			$s = step($s)
		} else if k == Square {
			$s = group(c, $s, Types)
		} else if fresh {
			$going = Bool.False
		} else if k == Quote {
			$s = quoted(c, hi, $s)
		} else if k == Colon {
			$s = type(c, hi, step($s), Bool.False)
		} else if k == Big {
			$s = chain(c, hi, $s)
		} else if [Name, DotName, DotBig, Dot, Dots, Op].contains(k) {
			# `Op` is the `/` in a path.
			$s = step($s)
		} else {
			$going = Bool.False
		}
	}
	whole(c, $s, from)
}

branch : Code, U64, State -> State
branch = |c, hi, s| {
	from = s.i
	left = pattern(c, hi, s, Bool.True)
	guarded = if (kind(c, hi, left.i) == If) expr({ ..c, guard: Bool.True }, hi, step(left), 0) else left
	if (kind(c, hi, guarded.i) == Arrow) whole(c, expr(c, hi, step(guarded), 0), from) else guarded
}

## Something in a list or a call.
item : Code, U64, State -> State
item = |c, hi, s| {
	from = s.i
	if (kind(c, hi, from) == Dots) whole(c, expr(c, hi, step(s), 0), from) else expr(c, hi, s, 0)
}

field : Code, U64, State -> State
field = |c, hi, s| {
	from = s.i
	if kind(c, hi, from) == Name and kind(c, hi, from + 1) == Colon {
		value = mark(c, expr(c, hi, { ..s, i: from + 2 }, 0), from + 2, Inside(Entry))
		end = value.i
		name = mark(c, { ..value, i: from + 1 }, from, Inside(Entry))
		whole(c, { ..name, i: end }, from)
	} else {
		item(c, hi, s)
	}
}

## An expression, with only operators in it that bind at least as strongly as `least`.
expr : Code, U64, State, U8 -> State
expr = |c, hi, start, least| {
	from = start.i
	var $s = first(c, hi, start)
	var $going = $s.i > from
	while $going {
		before = $s.i
		k = kind(c, hi, before)
		next = kind(c, hi, before + 1)
		if k == DotName or k == DotNumber {
			called = k == DotName and next == Round and !spaced(c, before + 1)
			$s = whole(c, if (called) group_parts(c, step($s), Args) else step($s), from)
		} else if k == Round and !spaced(c, before) {
			$s = whole(c, group_parts(c, $s, Args), from)
		} else if k == Dot and (next == Curly or next == Round) {
			$s = whole(c, if (next == Curly) group(c, step($s), Fields) else group_parts(c, step($s), Args), from)
		} else if k == Question {
			$s = whole(c, step($s), from)
		} else if k == Pipe or (k == Arrow and !c.guard) {
			# As Roc has it, these bind more strongly than any operator: `a + b |> c` is `a + (b |> c)`.
			$s = whole(c, piped(c, hi, step($s), k == Pipe), from)
		} else if k == Op {
			left = match c.t.get(before) {
				Ok(x) => x.left
				Err(_) => 0
			}
			if left >= least {
				$s = whole(c, expr(c, hi, step($s), right(left)), from)
			}
		}
		$going = $s.i > before
	}
	$s
}

right : U8 -> U8
right = |left| if (left == 2 or left == 18 or left == 20 or left == 22 or left == 32) left + 1 else if (left == 4 or left == 6) left - 1 else left

## What a value is passed on to. After `|>` that takes all calls after it that have no space before them.
piped : Code, U64, State, Bool -> State
piped = |c, hi, start, all| {
	from = start.i
	var $s = first(c, hi, start)
	var $going = $s.i > from
	while $going {
		k = kind(c, hi, $s.i)
		if !spaced(c, $s.i) and k == Round {
			$s = group_parts(c, $s, Args)
			$s = if (all) whole(c, $s, from) else $s
			$going = all
		} else if all and !spaced(c, $s.i) and (k == DotName or k == DotNumber or k == Question) {
			$s = whole(c, step($s), from)
		} else {
			$going = Bool.False
		}
	}
	$s
}

## An expression without anything after it.
first : Code, U64, State -> State
first = |c, hi, s| {
	from = s.i
	match kind(c, hi, from) {
		Name | Break | Dots => step(s)
		Number => whole(c, suffixed(c, hi, step(s)), from)
		Big => {
			named = chain(c, hi, s)
			if (kind(c, hi, named.i) == DotName and !spaced(c, named.i)) whole(c, step(named), from) else named
		}
		Quote | Line => whole(c, suffixed(c, hi, quoted(c, hi, s)), from)
		Square => group(c, s, Entries)
		Round => group(c, s, Exprs)
		Curly => whole(c, suffixed(c, hi, group(c, s, if (is_record(c, from)) Fields else Statements)), from)
		Bar => {
			var $args = step(s)
			while $args.i < hi and kind(c, hi, $args.i) != Bar {
				before = $args.i
				$args = argument(c, hi, pattern(c, hi, $args, Bool.False), before)
				if $args.i == before {
					$args = step($args)
				}
			}
			body = $args.i + 1
			done = whole(c, if ($args.i < hi) mark(c, expr(c, hi, step($args), 0), body, Inside(Function)) else $args, from)
			# With a name it's all of the definition.
			if (from > 1 and kind(c, hi, from - 1) == Assign and kind(c, hi, from - 2) == Name) done else mark(c, done, from, All(Function))
		}
		Unary => whole(c, expr(c, hi, step(s), 100), from)
		If => {
			then = expr(c, hi, expr(c, hi, step(s), 0), 0)
			whole(c, if (kind(c, hi, then.i) == Else) expr(c, hi, step(then), 0) else then, from)
		}
		Match => {
			on = expr(c, hi, step(s), 0)
			whole(c, if (kind(c, hi, on.i) == Curly) group(c, on, Branches) else on, from)
		}
		For => {
			each = pattern(c, hi, step(s), Bool.False)
			over = if (kind(c, hi, each.i) == In) expr(c, hi, step(each), 0) else each
			whole(c, expr(c, hi, over, 0), from)
		}
		While => whole(c, expr(c, hi, expr(c, hi, step(s), 0), 0), from)
		Before => {
			done = whole(c, expr(c, hi, step(s), 0), from)
			if (text_of(c, from).starts_with("expect")) mark(c, mark(c, done, from + 1, Inside(Test)), from, All(Test)) else done
		}
		_ => s
	}
}

## `A.B.C`
chain : Code, U64, State -> State
chain = |c, hi, s| {
	from = s.i
	end = chain_end(c, hi, from)
	if (end > from + 1) whole(c, { ..s, i: end }, from) else step(s)
}

chain_end : Code, U64, U64 -> U64
chain_end = |c, hi, i| if (kind(c, hi, i + 1) == DotBig and !spaced(c, i + 1)) chain_end(c, hi, i + 1) else i + 1

## With the type of a literal after it, if there is one: `1.U8`, `"a".Name`, `{ a: b }.Builder`.
suffixed : Code, U64, State -> State
suffixed = |c, hi, s| {
	from = s.i
	if (kind(c, hi, from) == DotBig and !spaced(c, from)) { ..s, i: chain_end(c, hi, from) } else s
}

quoted : Code, U64, State -> State
quoted = |c, hi, s| {
	from = s.i
	var $s = step(s)
	var $going = Bool.True
	while $going {
		k = kind(c, hi, $s.i)
		if k == Hole {
			$s = group_parts(c, $s, Exprs)
		} else if k == Text or (k == Unquote and kind(c, hi, $s.i + 1) == Line and kind(c, hi, from) == Line) {
			$s = step($s)
		} else if k == Line and kind(c, hi, from) == Line {
			$s = step($s)
		} else {
			$going = Bool.False
		}
	}
	whole(c, if (kind(c, hi, $s.i) == Unquote) step($s) else $s, from)
}

## Whether the `{` at `i` starts a record, and not a block.
is_record : Code, U64 -> Bool
is_record = |c, i| {
	hi = c.ends.get(i) ?? i
	next = kind(c, hi, i + 2)
	match kind(c, hi, i + 1) {
		End | Dots => Bool.True
		Name => next == Comma or (next == Colon and !has_statement(c, hi, i + 3, Bool.False))
		_ => Bool.False
	}
}

## Whether there's a `name =` before `hi`. A comma before it is one between fields, unless an arrow follows.
has_statement : Code, U64, U64, Bool -> Bool
has_statement = |c, hi, i, comma| match kind(c, hi, i) {
	End => Bool.False
	Round | Square | Curly | Hole => has_statement(c, hi, past_group(c, i), comma)
	Comma => has_statement(c, hi, i + 1, Bool.True)
	Arrow => has_statement(c, hi, i + 1, Bool.False)
	Name => if (kind(c, hi, i + 1) == Assign) !comma else has_statement(c, hi, i + 1, comma)
	_ => has_statement(c, hi, i + 1, comma)
}

## A pattern, or several with `|` between them if there may be.
pattern : Code, U64, State, Bool -> State
pattern = |c, hi, s, several| {
	from = s.i
	var $s = pattern_one(c, hi, s)
	while several and kind(c, hi, $s.i) == Bar {
		$s = whole(c, pattern_one(c, hi, step($s)), from)
	}
	if (kind(c, hi, $s.i) == As and kind(c, hi, $s.i + 1) == Name) whole(c, step(step($s)), from) else $s
}

pattern_one : Code, U64, State -> State
pattern_one = |c, hi, s| {
	from = s.i
	match kind(c, hi, from) {
		Name => step(s)
		Number | Quote | Line => first(c, hi, s)
		Unary => whole(c, first(c, hi, step(s)), from)
		Dots => if (kind(c, hi, from + 1) == Name) whole(c, step(step(s)), from) else step(s)
		Big => {
			named = chain(c, hi, s)
			k = kind(c, hi, named.i)
			next = kind(c, hi, named.i + 1)
			if k == Round and !spaced(c, named.i) {
				whole(c, group_parts(c, named, Patterns), from)
			} else if k == Dot and next == Round {
				whole(c, group_parts(c, step(named), Patterns), from)
			} else if k == Dot and next == Curly {
				whole(c, group(c, step(named), PatternFields), from)
			} else {
				named
			}
		}
		Round | Square => group(c, s, Patterns)
		Curly => group(c, s, PatternFields)
		_ => s
	}
}

pattern_field : Code, U64, State -> State
pattern_field = |c, hi, s| {
	from = s.i
	if (kind(c, hi, from) == Name and kind(c, hi, from + 1) == Colon) whole(c, pattern(c, hi, { ..s, i: from + 2 }, Bool.True), from) else pattern(c, hi, s, Bool.True)
}

## The type of something, and what has to be true `where` it's used.
type_after : Code, U64, State -> State
type_after = |c, hi, s| {
	typed = type(c, hi, s, Bool.True)
	if (kind(c, hi, typed.i) == Where and kind(c, hi, typed.i + 1) == Square) group(c, step(typed), TypeFields) else typed
}

## A type. With `several`, a comma may be one between the arguments of a function.
type : Code, U64, State, Bool -> State
type = |c, hi, s, several| {
	from = s.i
	var $s = type_one(c, hi, s)
	while several and kind(c, hi, $s.i) == Comma and has_arrow_after(c, hi, $s.i) {
		$s = type_one(c, hi, step($s))
	}
	if (kind(c, hi, $s.i) == Arrow) whole(c, type(c, hi, step($s), Bool.False), from) else $s
}

has_arrow_after : Code, U64, U64 -> Bool
has_arrow_after = |c, hi, i| match kind(c, hi, i) {
	Arrow => Bool.True
	Round | Square | Curly => has_arrow_after(c, hi, past_group(c, i))
	Name | Big | DotBig | Dots | Comma => has_arrow_after(c, hi, i + 1)
	_ => Bool.False
}

type_one : Code, U64, State -> State
type_one = |c, hi, s| {
	from = s.i
	match kind(c, hi, from) {
		Name if kind(c, hi, from + 1) == Quote => whole(c, quoted(c, hi, step(s)), from)
		Quote | Number => first(c, hi, s)
		Dots => {
			more = type_one(c, hi, step(s))
			if (more.i > from + 1) whole(c, more, from) else more
		}
		Name | Big => {
			named = chain(c, hi, s)
			if (kind(c, hi, named.i) == Round and !spaced(c, named.i)) whole(c, group_parts(c, named, Types), from) else named
		}
		Curly => group(c, s, TypeFields)
		Square => group(c, s, Types)
		Round => {
			end = c.ends.get(from) ?? from
			if has_arrow_after(c, end, from + 1) {
				inner = type(c, end, step(s), Bool.True)
				whole(c, { ..inner, i: if (kind(c, hi, end) == CloseRound) end + 1 else end }, from)
			} else {
				group(c, s, Types)
			}
		}
		_ => s
	}
}

## A field of a record type, also with a default. In a header the names may be strings, and after `where` they're methods.
type_field : Code, U64, State -> State
type_field = |c, hi, s| {
	from = s.i
	named = if (kind(c, hi, from) == Quote) quoted(c, hi, s) else if (kind(c, hi, from) == Name) step(s) else s
	method = if (named.i > from and (kind(c, hi, named.i) == DotName or kind(c, hi, named.i) == DotBig)) step(named) else named
	called = if (method.i > named.i and kind(c, hi, method.i) == Round) group_parts(c, method, Types) else method
	if called.i > from and kind(c, hi, called.i) == Colon {
		typed = type(c, hi, step(called), Bool.True)
		is_default = kind(c, hi, typed.i) == Op
		whole(c, if (is_default) expr(c, hi, step(typed), 0) else typed, from)
	} else if called.i > named.i {
		whole(c, called, from)
	} else {
		type(c, hi, { ..called, i: from }, Bool.False)
	}
}

## The parts of `text` with a name, outermost and first one first, but not its smallest pieces.
shown : Str -> List(Str)
shown = |text| {
	bytes = text.to_utf8()
	found = parts(text).keep_if(|p| p.is == Named or p.is == Mark)
	big = found.keep_if(|p| found.any(|q| q.from >= p.from and q.to <= p.to and q.to - q.from < p.to - p.from))
	in_order = sorted(big)
	in_order.fold(
		[],
		|out, p| {
			one = Str.from_utf8_lossy(bytes.sublist({ start: p.from, len: p.to - p.from }))
			if (out.last() == Ok(one)) out else out.append(one)
		},
	)
}

expect shown("a = b + c * d - e") == ["a = b + c * d - e", "b + c * d - e", "b + c * d", "c * d"]

expect shown("a = b.c(d)?.e") == ["a = b.c(d)?.e", "b.c(d)?.e", "b.c(d)?", "b.c(d)"]

expect shown("f = |a| b(a)") == ["f = |a| b(a)", "|a| b(a)", "b(a)"]

expect shown("f : A, B(c) -> D") == ["f : A, B(c) -> D", "A, B(c) -> D", "B(c)"]

expect shown("a = \"b\${c(d)}\"") == ["a = \"b\${c(d)}\"", "\"b\${c(d)}\"", "c(d)"]

expect shown("a = { b: 1, c }") == ["a = { b: 1, c }", "{ b: 1, c }", "b: 1"]

expect shown("a = { b = 1\nc }") == ["a = { b = 1\nc }", "{ b = 1\nc }", "b = 1"]

expect shown("a = match b { C(d) | E if d => f }") == ["a = match b { C(d) | E if d => f }", "match b { C(d) | E if d => f }", "{ C(d) | E if d => f }", "C(d) | E if d => f", "C(d) | E", "C(d)"]

expect shown("a = if b { c } else d") == ["a = if b { c } else d", "if b { c } else d", "{ c }"]

# An opening bracket without a closing one only goes on to the next definition.
expect shown("a = [b, (c\nd = e(f)") == ["a = [b, (c", "[b, (c", "(c", "d = e(f)", "e(f)"]

expect shown("(a + b, c\nd = 1") == ["(a + b, c", "a + b", "d = 1"]

expect shown("a = -b + c |> d") == ["a = -b + c |> d", "-b + c |> d", "-b", "c |> d"]

expect shown("a = -b |> c") == ["a = -b |> c", "-b |> c", "b |> c"]

expect shown("A : { b : C, D -> E, f : G }") == ["A : { b : C, D -> E, f : G }", "{ b : C, D -> E, f : G }", "b : C, D -> E", "C, D -> E", "f : G"]

# Each line of these has its own quotes.
expect shown("a = \"\"\"b\n\"\"\"c\nd = 1") == ["a = \"\"\"b\n\"\"\"c", "\"\"\"b\n\"\"\"c", "d = 1"]

sorted : List(Syntax.Part) -> List(Syntax.Part)
sorted = |list| list.sort_with(|a, b| if (a.from < b.from or (a.from == b.from and a.to > b.to)) Before else if (a.from == b.from and a.to == b.to) Same else After)

## The text of all that's marked as `is`.
marked : Str, Syntax.Is -> List(Str)
marked = |text, is| sorted(parts(text).keep_if(|p| p.is == is)).map(|p| Str.from_utf8_lossy(text.to_utf8().sublist({ start: p.from, len: p.to - p.from })))

expect marked("f : A -> B\nf = |a, b| c(|d| e)\n\ng = 1", All(Function)) == ["f : A -> B\nf = |a, b| c(|d| e)", "|d| e"]

expect marked("f = |a, b| c(|d| e)", Inside(Function)) == ["c(|d| e)", "e"]

expect marked("a = |b, c| d.e(f, [g, h])", All(Argument)) == ["b,", "c", "f,", "[g, h]"]

expect marked("a = b(c, d + e)", Inside(Argument)) == ["c", "d + e"]

expect marked("a = [b, { c: d, e }]", All(Entry)) == ["b", "{ c: d, e }", "c: d", "e"]

expect marked("A(b) := [C].{ d = 1 }", Inside(Type)) == ["[C].{ d = 1 }"]

expect marked("expect a == b\nc = 1", All(Test)) == ["expect a == b"]

expect marked("# a\n\n# b\nc = 1 # d", All(Comment)) == ["# a\n\n# b", "# d"]

expect marked("a = \"b (\${c(\"d\")}\" # e\nf = '('", Text) == ["\"b (\${c(\"d\")}\"", "\"d\"", "# e", "'('"]

expect marked("a = \"b (\${c(\"d\")}\"", Code) == ["\${c(\"d\")}"]
