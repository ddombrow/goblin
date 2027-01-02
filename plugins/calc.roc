app [commands] { pf: platform "platform/main.roc" }

import pf.Editor

## A calculator in any file. `:calc` puts the answer after each `=>`, and a new one in place of an old one:
##
##     rent = 1_250
##     food = 412.35
##     total = sum => 1662.35
##     total + 20% => 1994.82
##
## A line can name what it calculates, for the lines after it, and can be in a comment or a list. `sum` is all that
## was named since the last empty line or `sum`, unless you name something `sum` yourself. There's `+ - * / ^`,
## brackets, `20%` and `round(x, 2)`, and numbers are exact: `0.1 + 0.2` is `0.3`. `:calc 12 * total` only says the
## answer.
commands : List(Editor.Command)
commands = [{ name: "calc", doc: "Put the answer after each `=>`, or say what the sum after the command is", gets: Everything, run: calc }]

calc : Editor.Context -> List(Editor.Action)
calc = |c| {
	sheet = read((c.texts.first() ?? { from: 0, line: 0, text: "" }).text, c.comment.line)
	if c.arg.trim().is_empty() {
		said = Str.join_with([counted(sheet)].concat(sheet.wrong.take_first(1)), "; ")
		if (sheet.edits.is_empty()) [Status(said)] else [Change(sheet.edits), Status(said)]
	} else {
		match answer(c.arg, sheet) {
			Ok(n) => [Status("${c.arg.trim()} = ${written(n)}")]
			Err(Wrong(why)) => [Status(why)]
		}
	}
}

counted : Sheet -> Str
counted = |sheet| match (sheet.edits.len(), sheet.answers) {
	(0, 0) => if (sheet.wrong.is_empty()) "there's nothing to calculate: put `=>` after a sum" else "no answers"
	(0, _) => "the answers are right already"
	(1, _) => "1 new answer"
	(n, _) => "${n.to_str()} new answers"
}

# The lines

## What's known after some lines: the names, what `sum` is, and what to change.
Sheet : { names : Dict(Str, Dec), sum : Try(Dec, [Wrong(Str)]), edits : List(Editor.Edit), answers : U64, wrong : List(Str) }

nothing_yet : Sheet
nothing_yet = { names: Dict.empty(), sum: Ok(0), edits: [], answers: 0, wrong: [] }

read : Str, List(Str) -> Sheet
read = |text, marks| {
	var $sheet = nothing_yet
	var $from = 0
	var $line = 1
	for whole in text.split_on("\n") {
		line = whole.drop_suffix("\r")
		if line.contains("=") {
			$sheet = read_line($sheet, line, marks, $from, $line)
		} else if without_mark(line.trim(), marks).is_empty() {
			$sheet = { ..$sheet, sum: Ok(0) }
		}
		$from = $from + whole.count_utf8_bytes() + 1
		$line = $line + 1
	}
	$sheet
}

read_line : Sheet, Str, List(Str), U64, U64 -> Sheet
read_line = |sheet, line, marks, from, number| match line.split_last("=>") {
	Ok({ before, after }) => {
		# Something else after it is code, such as `1 => "one",`.
		if after.trim().is_empty() or Dec.from_str(after.trim()).is_ok() {
			{ name, sum } = parts(before, marks)
			match answer(sum, sheet) {
				Ok(n) => {
					start = from + before.count_utf8_bytes() + 2
					new = " ${written(n)}"
					edits = if (after == new) sheet.edits else sheet.edits.append({ from: start, to: from + line.count_utf8_bytes(), text: new })
					named({ ..sheet, edits, answers: sheet.answers + 1 }, name, sum, Ok(n))
				}
				Err(Wrong(why)) => named({ ..sheet, wrong: sheet.wrong.append("line ${number.to_str()}: ${why}") }, name, sum, Err(Wrong(why)))
			}
		} else {
			sheet
		}
	}
	Err(_) => {
		{ name, sum } = parts(line, marks)
		if (name.is_empty()) sheet else named(sheet, name, sum, answer(sum, sheet))
	}
}

## What a line names, if it does, and the sum itself.
parts : Str, List(Str) -> { name : Str, sum : Str }
parts = |line, marks| {
	text = without_mark(line.trim(), marks)
	match text.split_first("=") {
		Ok({ before, after }) => {
			# `- a = 1` is in a list, while `- 1` is less than 0.
			name = before.trim().drop_prefix("- ").drop_prefix("* ").trim()
			# `a == 1` compares.
			if (is_name(name) and !after.starts_with("=")) { name, sum: after } else { name: "", sum: text }
		}
		Err(_) => { name: "", sum: text }
	}
}

without_mark : Str, List(Str) -> Str
without_mark = |text, marks| {
	# The longest one, as `///` starts with `//`.
	var $mark = ""
	for mark in marks {
		$mark = if (mark.count_utf8_bytes() > $mark.count_utf8_bytes() and text.starts_with(mark)) mark else $mark
	}
	text.drop_prefix($mark).trim()
}

is_name : Str -> Bool
is_name = |text| match tokens(text) {
	Ok([Name(_)]) => Bool.True
	_ => Bool.False
}

## A name for something that isn't a sum is forgotten, so that no answer uses an older one. A `sum` that's
## part of a mistake still ends there, so that those after it are right.
named : Sheet, Str, Str, Try(Dec, [Wrong(Str)]) -> Sheet
named = |sheet, name, sum, got| {
	is_sum = tokens(sum).map_ok(|all| all.contains(Name("sum"))) ?? Bool.False
	total = if (is_sum) Ok(0) else sheet.sum
	if name.is_empty() {
		{ ..sheet, sum: total }
	} else {
		match got {
			Ok(n) => { ..sheet, names: sheet.names.insert(name, n), sum: if (is_sum) total else plus(total, n) }
			Err(_) => { ..sheet, names: sheet.names.remove(name), sum: total }
		}
	}
}

plus : Try(Dec, [Wrong(Str)]), Dec -> Try(Dec, [Wrong(Str)])
plus = |so_far, n| fits(so_far?.plus_try(n))

written : Dec -> Str
written = |n| n.to_str().drop_suffix(".0")

# The sums

Token : [Number(Dec), Name(Str), Mark(U8)]

Sum := [Number(Dec), Name(Str), Minus(Sum), Percent(Sum), Round(Sum, Sum), Both(Sum, [Plus, Less, Times, Over, Power], Sum)]

Parsed : Try({ sum : Sum, rest : List(Token) }, [Wrong(Str)])

answer : Str, Sheet -> Try(Dec, [Wrong(Str)])
answer = |text, sheet| {
	{ sum, rest } = added(tokens(text)?)?
	match rest {
		[] => value(sum, sheet)
		[token, ..] => Err(Wrong("${shown(token)} doesn't belong there"))
	}
}

tokens : Str -> Try(List(Token), [Wrong(Str)])
tokens = |text| {
	bytes = text.to_utf8()
	var $out = []
	var $at = 0
	while $at < bytes.len() {
		b = bytes.get($at) ?? 0
		if is_digit(b) {
			end = end_of(bytes, $at, |x| is_digit(x) or x == '_' or x == '.')
			digits = part(bytes, $at, end)
			match Dec.from_str(digits.replace_each("_", "")) {
				Ok(n) => {
					$out = $out.append(Number(n))
				}
				Err(_) => {
					return Err(Wrong("${digits} is no number, or too big"))
				}
			}
			$at = end
		} else if is_letter(b) {
			end = end_of(bytes, $at, |x| is_letter(x) or is_digit(x))
			$out = $out.append(Name(part(bytes, $at, end)))
			$at = end
		} else {
			$out = if (b == ' ' or b == '\t') $out else $out.append(Mark(b))
			$at = $at + 1
		}
	}
	Ok($out)
}

end_of : List(U8), U64, (U8 -> Bool) -> U64
end_of = |bytes, at, is_in| {
	var $at = at
	while $at < bytes.len() and is_in(bytes.get($at) ?? 0) {
		$at = $at + 1
	}
	$at
}

part : List(U8), U64, U64 -> Str
part = |bytes, from, to| Str.from_utf8_lossy(bytes.sublist({ start: from, len: to - from }))

is_digit : U8 -> Bool
is_digit = |b| b >= '0' and b <= '9'

is_letter : U8 -> Bool
is_letter = |b| b == '_' or (b >= 'a' and b <= 'z') or (b >= 'A' and b <= 'Z') or b >= 128

shown : Token -> Str
shown = |token| match token {
	Number(n) => written(n)
	Name(name) => "`${name}`"
	Mark(b) => "`${Str.from_utf8_lossy([b])}`"
}

## `+` and `-`, which come last.
added : List(Token) -> Parsed
added = |all| {
	{ sum, rest } = multiplied(all)?
	more_added(sum, rest)
}

more_added : Sum, List(Token) -> Parsed
more_added = |left, all| match all {
	[Mark('+'), .. as after] => {
		{ sum, rest } = multiplied(after)?
		more_added(Both(left, Plus, sum), rest)
	}
	[Mark('-'), .. as after] => {
		{ sum, rest } = multiplied(after)?
		more_added(Both(left, Less, sum), rest)
	}
	_ => Ok({ sum: left, rest: all })
}

multiplied : List(Token) -> Parsed
multiplied = |all| {
	{ sum, rest } = signed(all)?
	more_multiplied(sum, rest)
}

more_multiplied : Sum, List(Token) -> Parsed
more_multiplied = |left, all| match all {
	[Mark('*'), .. as after] => {
		{ sum, rest } = signed(after)?
		more_multiplied(Both(left, Times, sum), rest)
	}
	[Mark('/'), .. as after] => {
		{ sum, rest } = signed(after)?
		more_multiplied(Both(left, Over, sum), rest)
	}
	_ => Ok({ sum: left, rest: all })
}

## `-2 ^ 2` is -4, as on paper.
signed : List(Token) -> Parsed
signed = |all| match all {
	[Mark('-'), .. as after] => {
		{ sum, rest } = signed(after)?
		Ok({ sum: Minus(sum), rest })
	}
	[Mark('+'), .. as after] => signed(after)
	_ => {
		{ sum, rest } = with_percent(all)?
		match rest {
			[Mark('^'), .. as after] => {
				power = signed(after)?
				Ok({ sum: Both(sum, Power, power.sum), rest: power.rest })
			}
			_ => Ok({ sum, rest })
		}
	}
}

with_percent : List(Token) -> Parsed
with_percent = |all| {
	{ sum, rest } = single(all)?
	match rest {
		[Mark('%'), .. as after] => Ok({ sum: Percent(sum), rest: after })
		_ => Ok({ sum, rest })
	}
}

single : List(Token) -> Parsed
single = |all| match all {
	[Number(n), .. as rest] => Ok({ sum: Number(n), rest })
	[Name("round"), Mark('('), .. as after] => {
		{ sum, rest } = added(after)?
		match rest {
			[Mark(','), .. as digits] => {
				places = added(digits)?
				Ok({ sum: Round(sum, places.sum), rest: closed(places.rest)? })
			}
			_ => Ok({ sum: Round(sum, Number(0)), rest: closed(rest)? })
		}
	}
	[Name(name), .. as rest] => Ok({ sum: Name(name), rest })
	[Mark('('), .. as after] => {
		{ sum, rest } = added(after)?
		Ok({ sum, rest: closed(rest)? })
	}
	[token, ..] => Err(Wrong("${shown(token)} doesn't belong there"))
	[] => Err(Wrong("there's something missing at the end"))
}

closed : List(Token) -> Try(List(Token), [Wrong(Str)])
closed = |all| match all {
	[Mark(')'), .. as rest] => Ok(rest)
	_ => Err(Wrong("there's a `)` missing"))
}

value : Sum, Sheet -> Try(Dec, [Wrong(Str)])
value = |sum, sheet| match sum {
	Number(n) => Ok(n)
	Name(name) => match sheet.names.get(name) {
		Ok(n) => Ok(n)
		Err(_) => if (name == "sum") sheet.sum else Err(Wrong("there's no `${name}` before this"))
	}
	Minus(a) => fits(Dec.minus_try(0, value(a, sheet)?))
	Percent(a) => over(value(a, sheet)?, 100)
	Round(a, places) => {
		digits = value(places, sheet)?
		if digits < 0 or digits > 18 or digits != digits.trunc() {
			Err(Wrong("it can't round to ${written(digits)} places"))
		} else {
			fits(value(a, sheet)?.round_to_try({ step: over(1, power(10, digits)?)?, ties: AwayFromZero }))
		}
	}
	# `80 + 20%` is 20% more than 80.
	Both(a, Plus, Percent(b)) => part_of(a, b, sheet, |whole, some| whole.plus_try(some))
	Both(a, Less, Percent(b)) => part_of(a, b, sheet, |whole, some| whole.minus_try(some))
	Both(a, by, b) => {
		left = value(a, sheet)?
		right = value(b, sheet)?
		match by {
			Plus => fits(left.plus_try(right))
			Less => fits(left.minus_try(right))
			Times => times(left, right)
			Over => over(left, right)
			Power => power(left, right)
		}
	}
}

part_of : Sum, Sum, Sheet, (Dec, Dec -> Try(Dec, [Overflow])) -> Try(Dec, [Wrong(Str)])
part_of = |a, b, sheet, join| {
	whole = value(a, sheet)?
	some = times(whole, over(value(b, sheet)?, 100)?)?
	fits(join(whole, some))
}

fits : Try(Dec, [Overflow]) -> Try(Dec, [Wrong(Str)])
fits = |got| got.map_err(|_| Wrong("that gets too big"))

over : Dec, Dec -> Try(Dec, [Wrong(Str)])
over = |a, b| if b == 0 {
	Err(Wrong("that divides by 0"))
} else if has_room(a.to_f64() / b.to_f64()) {
	Ok(a / b)
} else {
	Err(Wrong("that gets too big"))
}

times : Dec, Dec -> Try(Dec, [Wrong(Str)])
times = |a, b| if (has_room(a.to_f64() * b.to_f64())) Ok(a * b) else Err(Wrong("that gets too big"))

## A `Dec` goes up to a little more than this, and one that gets bigger would end the plugin.
has_room : F64 -> Bool
has_room = |n| n.abs() < 170000000000000000000

power : Dec, Dec -> Try(Dec, [Wrong(Str)])
power = |base, count| if count != count.trunc() or count.abs() > 10000 {
	Err(Wrong("a power has to be a whole number, up to 10000"))
} else if count < 0 {
	over(1, power(base, -count)?)
} else if count == 0 {
	Ok(1)
} else {
	half = power(base, (count / 2).trunc())?
	even = times(half, half)?
	if (count % 2 == 0) Ok(even) else times(even, base)
}

## The answer to a sum by itself.
solved : Str -> Str
solved = |text| match answer(text, nothing_yet) {
	Ok(n) => written(n)
	Err(Wrong(why)) => why
}

sums : List((Str, Str))
sums = [
	("0.1 + 0.2", "0.3"),
	("1_000 * 1.5", "1500"),
	("2 + 3 * 4", "14"),
	("(2 + 3) * 4", "20"),
	("10 - 2 - 3", "5"),
	("100 / 10 / 2", "5"),
	("1 / 4", "0.25"),
	("-2 ^ 2", "-4"),
	("(-2) ^ 2", "4"),
	("2 ^ 3 ^ 2", "512"),
	("2 ^ -1", "0.5"),
	("3 - -2", "5"),
	("80 + 20%", "96"),
	("80 - 20%", "64"),
	("80 * 20%", "16"),
	("100 + 5 + 10%", "115.5"),
	("20% ^ 2", "0.04"),
	("100 + 5 ^ 2%", "a power has to be a whole number, up to 10000"),
	("+5 - +2", "3"),
	("10 ^ +2", "100"),
	("10 ^ 20", "100000000000000000000"),
	("(-1) ^ 9999", "-1"),
	("1.5 ^ 0", "1"),
	("round(2 / 3)", "1"),
	("round(2 / 3, 2)", "0.67"),
	("round(-2.5)", "-3"),
	("round(1, 18)", "1"),
	("round(1, 19)", "it can't round to 19 places"),
	("1 / 0", "that divides by 0"),
	("0 ^ -1", "that divides by 0"),
	("10 ^ 30", "that gets too big"),
	("1 ^ 1000000", "a power has to be a whole number, up to 10000"),
	("1 +", "there's something missing at the end"),
	("", "there's something missing at the end"),
	("(1", "there's a `)` missing"),
	("1 2", "2 doesn't belong there"),
	("* 2", "`*` doesn't belong there"),
	("1.2.3", "1.2.3 is no number, or too big"),
	("é", "there's no `é` before this"),
]

expect sums.keep_if(|(text, wanted)| solved(text) != wanted) == []

## A file after `:calc`, and what it says.
after : List(Str) -> (List(Str), Str)
after = |lines| {
	text = Str.join_with(lines, "\n")
	c = Editor.on_lines([text])
	match calc({ ..c, comment: { ..c.comment, line: ["//", "///"] } }) {
		[Change(edits), Status(said)] => (Editor.after(text, edits).split_on("\n"), said)
		[Status(said)] => (lines, said)
		_ => ([], "")
	}
}

expect after(["rent = 1_250", "- food = 412.35", "total = sum =>", "", "x = 1", "// total + 20% => 7", "sum =>"]) == (["rent = 1_250", "- food = 412.35", "total = sum => 1662.35", "", "x = 1", "// total + 20% => 1994.82", "sum => 1"], "3 new answers")
# After a `sum` the next one starts again.
expect after(["a = 1", "b = sum =>", "c = 5", "sum =>"]) == (["a = 1", "b = sum => 1", "c = 5", "sum => 5"], "2 new answers")
expect after(["1 + 1 => 2"]) == (["1 + 1 => 2"], "the answers are right already")
expect after(["1 + 1 => 3\r", "2 =>\r"]) == (["1 + 1 => 2\r", "2 => 2\r"], "2 new answers")
# Code stays as it is.
expect after(["1 => \"one\",", "(a) => a + 1", "if a == 3 {"]) == (["1 => \"one\",", "(a) => a + 1", "if a == 3 {"], "there's nothing to calculate: put `=>` after a sum")
# An older `a` isn't used for the newer one, and an old answer stays when there's no new one.
expect after(["a = 1", "a = f(x)", "a + 1 => 2"]) == (["a = 1", "a = f(x)", "a + 1 => 2"], "no answers; line 3: there's no `a` before this")
expect after(["b =>", "1 =>"]) == (["b =>", "1 => 1"], "1 new answer; line 1: there's no `b` before this")
expect calc({ ..Editor.on_lines(["a = 4"]), arg: "a * 3" }) == [Status("a * 3 = 12")]
expect after(["/// a = 1", "/// a + 2 =>"]) == (["/// a = 1", "/// a + 2 => 3"], "1 new answer")
# This compares, and names nothing.
expect after(["a = 1", "a == 3", "a =>"]) == (["a = 1", "a == 3", "a => 1"], "1 new answer")
# What comes after a mistake is what it'll be once that's put right.
expect after(["a = 1", "b = sum + x =>", "c = 5", "sum =>"]) == (["a = 1", "b = sum + x =>", "c = 5", "sum => 5"], "1 new answer; line 2: there's no `x` before this")
expect after(["a = 1", "sum + x =>", "c = 5", "sum =>"]) == (["a = 1", "sum + x =>", "c = 5", "sum => 5"], "1 new answer; line 2: there's no `x` before this")
# A `sum` of your own is a name like any other.
expect after(["a = 1", "sum = 7", "", "sum =>"]) == (["a = 1", "sum = 7", "", "sum => 7"], "1 new answer")
expect after(["// a = 1", "//", "// b = 2", "// sum =>"]) == (["// a = 1", "//", "// b = 2", "// sum => 2"], "1 new answer")
expect after(["a = 10 ^ 20", "b = a", "sum =>", "c = 1", "sum =>"]) == (["a = 10 ^ 20", "b = a", "sum =>", "c = 1", "sum => 1"], "1 new answer; line 3: that gets too big")
