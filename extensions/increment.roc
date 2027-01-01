app [commands] { pf: platform "platform/main.roc" }

import pf.Editor

## Adds the count, or the number after the command, to each selected number or date. As in Helix, except that a cursor on
## a digit is enough to change the whole number. After `"#` each selection gets one more than the one before it.
commands : List(Editor.Command)
commands = [
	{ name: "increment", doc: "Add to the number under the cursor", gets: Lines, run: |c| run(c, 1) },
	{ name: "decrement", doc: "Subtract from the number under the cursor", gets: Lines, run: |c| run(c, -1) },
]

run : Editor.Context, I64 -> List(Editor.Action)
run = |c, sign| {
	step = if (c.arg.is_empty()) I64.from_str(c.count.to_str()) ?? 1 else I64.from_str(c.arg) ?? 0
	if step == 0 or step < -1000000000000 or step > 1000000000000 {
		[Status("by how much? ${c.arg} isn't a number for that")]
	} else {
		change(c, sign * step, if (c.register == "#") sign else 0)
	}
}

change : Editor.Context, I64, I64 -> List(Editor.Action)
change = |c, first, more| {
	var $edits = []
	var $selections = []
	# How much longer the text got so far, and where the last selection or number ended.
	var $longer = 0
	var $done = 0
	var $amount = first
	# Both lists are in order.
	var $line = 0
	for s in c.selections {
		while ends(c, $line) < s.from {
			$line = $line + 1
		}
		if s.from >= $done {
			match next(c.texts.get($line) ?? { from: 0, line: 0, text: "" }, s, $amount, $done) {
				Ok(edit) => {
					from = moved(edit.from, $longer)
					$edits = $edits.append(edit)
					$selections = $selections.append({ from, to: from + edit.text.count_utf8_bytes(), back: Bool.False })
					$longer = $longer + signed(edit.text.count_utf8_bytes()) - signed(edit.to - edit.from)
					$done = edit.to
				}
				Err(_) => {
					$selections = $selections.append({ ..s, from: moved(s.from, $longer), to: moved(s.to, $longer) })
					$done = s.to
				}
			}
		}
		$amount = $amount + more
	}
	edits = $edits
	if (edits.is_empty()) [Status("there's no number there")] else [Change(edits), Select($selections)]
}

ends : Editor.Context, U64 -> U64
ends = |c, i| match c.texts.get(i) {
	Ok(t) => t.from + t.text.count_utf8_bytes()
	Err(_) => 18446744073709551615
}

signed : U64 -> I64
signed = |n| n.to_i64_wrap()

moved : U64, I64 -> U64
moved = |at, by| (signed(at) + by).to_u64_wrap()

## The change to the number that's selected, or that the cursor is on. One that starts before `least` belongs in part to
## the selection before.
next : Editor.Text, Editor.Selection, I64, U64 -> Try(Editor.Edit, [None])
next = |line, s, amount, least| {
	bytes = line.text.to_utf8()
	at = s.from - line.from
	end = s.to - line.from
	found = if (end == at + 1) around(bytes, at) else { from: at, to: end }
	if found.to > bytes.len() or found.from >= found.to or line.from + found.from < least {
		Err(None)
	} else {
		text = Str.from_utf8_lossy(slice(bytes, found.from, found.to))
		new = match add(text, amount) {
			Ok(number) => Ok(number)
			Err(_) => add_to_date(text, amount)
		}
		match new {
			Ok(other) => Ok({ from: line.from + found.from, to: line.from + found.to, text: other })
			Err(_) => Err(None)
		}
	}
}

slice : List(U8), U64, U64 -> List(U8)
slice = |bytes, from, to| bytes.sublist({ start: from, len: to - from })

## Where the number around a byte is, if there's one.
around : List(U8), U64 -> { from : U64, to : U64 }
around = |bytes, at| {
	word = grow(bytes, at, |b| is_digit(b) or b == '_' or (b >= 'a' and b <= 'z') or (b >= 'A' and b <= 'Z'))
	if word.to == at {
		# It's on what comes after a word.
		{ from: at, to: at }
	} else if base_of(slice(bytes, word.from, word.to)) != 10 {
		word
	} else if is_digit(bytes.get(at) ?? 0) {
		part = grow(bytes, at, |b| is_digit(b) or b == '_')
		from = first_digit(bytes, part.from)
		to = last_digit(bytes, part.to)
		before = if (from > 1) bytes.get(from - 2) ?? 0 else 0
		# In `a-1` it's no sign.
		is_sign = from == part.from and from > 0 and bytes.get(from - 1) == Ok('-') and !(is_word(before) or before == ')' or before == ']')
		{ from: if (is_sign) from - 1 else from, to }
	} else {
		{ from: at, to: at }
	}
}

first_digit : List(U8), U64 -> U64
first_digit = |bytes, i| if (bytes.get(i) == Ok('_')) first_digit(bytes, i + 1) else i

last_digit : List(U8), U64 -> U64
last_digit = |bytes, i| if (i > 0 and bytes.get(i - 1) == Ok('_')) last_digit(bytes, i - 1) else i

grow : List(U8), U64, (U8 -> Bool) -> { from : U64, to : U64 }
grow = |bytes, at, is_in| {
	var $from = at
	var $to = at
	while $from > 0 and is_in(bytes.get($from - 1) ?? 0) {
		$from = $from - 1
	}
	while $to < bytes.len() and is_in(bytes.get($to) ?? 0) {
		$to = $to + 1
	}
	{ from: $from, to: $to }
}

is_digit : U8 -> Bool
is_digit = |b| b >= '0' and b <= '9'

is_word : U8 -> Bool
is_word = |b| is_digit(b) or b == '_' or (b >= 'a' and b <= 'z') or (b >= 'A' and b <= 'Z') or b >= 128

base_of : List(U8) -> I128
base_of = |bytes| match bytes {
	['0', 'x', _, ..] => 16
	['0', 'o', _, ..] => 8
	['0', 'b', _, ..] => 2
	_ => 10
}

## What a digit is worth, or 99.
worth : U8 -> I128
worth = |b| if is_digit(b) {
	(b - '0').to_i128()
} else if b >= 'a' and b <= 'f' {
	(b - 'a').to_i128() + 10
} else if b >= 'A' and b <= 'F' {
	(b - 'A').to_i128() + 10
} else {
	99
}

## `text` with `amount` added, if it's a number. It keeps its leading zeros, and its `_`s. Only decimal ones can go below 0.
add : Str, I64 -> Try(Str, [NotANumber])
add = |text, amount| match I64.from_str(text) {
	# Most are like this, and it's much quicker. If it's written in any other way, such as with zeros before it, it has to keep that.
	Ok(n) => if (n > -1000000000000000000 and n < 1000000000000000000 and n.to_str() == text) Ok((n + amount).to_str()) else add_digits(text, amount)
	Err(_) => add_digits(text, amount)
}

## The same for any number, digit by digit.
add_digits : Str, I64 -> Try(Str, [NotANumber])
add_digits = |text, amount| {
	bytes = text.to_utf8()
	base = base_of(bytes)
	is_negative = base == 10 and bytes.first() == Ok('-')
	digits = bytes.drop_first(if (base != 10) 2 else if (is_negative) 1 else 0)
	used = digits.keep_if(|b| b != '_')
	wrong = used.is_empty() or digits.first() == Ok('_') or digits.last() == Ok('_') or used.any(|b| worth(b) >= base)
	# So that nothing here gets too big for 128 bits.
	if wrong or used.len() > (if (base == 10) 36 else if (base == 16) 31 else if (base == 8) 41 else 125) {
		Err(NotANumber)
	} else {
		value = used.fold(0, |n, b| n * base + worth(b))
		sum = (if (is_negative) -value else value) + amount.to_i128()
		new = if (base != 10 and sum < 0) 0 else sum
		keeps_width = base != 10 or used.first() == Ok('0')
		capitals = used.count_if(|b| b >= 'A' and b <= 'F') > used.count_if(|b| b >= 'a' and b <= 'f')
		out = with_breaks(written(new.abs(), base, if (keeps_width) used.len() else 1, capitals), breaks(digits), used.len())
		start = if (base != 10) bytes.take_first(2) else if (new < 0) ['-'] else []
		Ok(Str.from_utf8_lossy(start.concat(out)))
	}
}

written : I128, I128, U64, Bool -> List(U8)
written = |value, base, least, capitals| {
	var $n = value
	var $out = []
	while $n > 0 or $out.len() < least {
		d = ($n % base).to_u8_wrap()
		$out = $out.append(if (d < 10) '0' + d else if (capitals) 'A' + d - 10 else 'a' + d - 10)
		$n = $n // base
	}
	$out.fold_rev([], |b, back| back.append(b))
}

## How many digits there are after each `_`.
breaks : List(U8) -> List(U64)
breaks = |digits| {
	var $after = digits.count_if(|b| b != '_')
	var $out = []
	for b in digits {
		if b == '_' {
			$out = $out.append($after)
		} else {
			$after = $after - 1
		}
	}
	$out
}

## Puts the `_`s back. A number that has become longer gets more of them, as far apart as the first two were.
with_breaks : List(U8), List(U64), U64 -> List(U8)
with_breaks = |digits, after, was| {
	first = after.first() ?? 0
	apart = match after {
		[a, b, ..] => a - b
		_ => first
	}
	var $out = []
	var $left = digits.len()
	for b in digits {
		is_new = digits.len() > was and apart > 0 and $left > first and ($left - first) % apart == 0
		count = if ($left == digits.len()) 0 else if (is_new) 1 else after.count_if(|n| n == $left)
		$out = $out.concat(List.repeat('_', count)).append(b)
		$left = $left - 1
	}
	$out
}

## A date gets days added, and a time minutes.
Moment : { year : I64, month : I64, day : I64, hour : I64, minute : I64, second : I64, half : [None, Morning, Evening], weekday : I64 }

## Helix's, where a letter is a part of the date: `Y` the year, `m` and `d` the month and day, `H` `M` `S` the time, `I` the
## hour up to 12, with `p` or `P` for the half of the day, and `a` and `b` the names of the weekday and month.
formats : List(Str)
formats = [
	"Y-m-d H:M:S",
	"Y/m/d H:M:S",
	"Y-m-d H:M",
	"Y/m/d H:M",
	"Y-m-d",
	"Y/m/d",
	"a b d Y",
	"d-b-Y",
	"Y b d",
	"b d, Y",
	"I:M:S P",
	"I:M P",
	"I:M:S p",
	"I:M p",
	"H:M:S",
	"H:M",
]

add_to_date : Str, I64 -> Try(Str, [NotADate])
add_to_date = |text, amount| {
	var $out = Err(NotADate)
	for format in formats {
		if $out == Err(NotADate) {
			$out = match read(format.to_utf8(), text.to_utf8(), { year: 1970, month: 1, day: 1, hour: 0, minute: 0, second: 0, half: None, weekday: -1 }) {
				Ok(moment) => later(moment, amount, format.contains("Y"), format.contains("M"), format)
				Err(_) => Err(NotADate)
			}
		}
	}
	$out
}

later : Moment, I64, Bool, Bool, Str -> Try(Str, [NotADate])
later = |m, amount, has_date, has_time, format| {
	day = days(m.year, m.month, m.day)
	hour = match m.half {
		None => m.hour
		Morning => m.hour % 12
		Evening => m.hour % 12 + 12
	}
	minutes = hour * 60 + m.minute + (if (has_time) amount else 0)
	past = floor(minutes, 1440)
	date = date_of(day + (if (has_time) past else amount))
	left = minutes - past * 1440
	is_real = date_of(day) == { year: m.year, month: m.month, day: m.day } and (m.weekday < 0 or m.weekday == weekday(day))
	if !is_real or (has_date and (date.year < 0 or date.year > 9999)) {
		Err(NotADate)
	} else {
		Ok(write(format.to_utf8(), { year: date.year, month: date.month, day: date.day, hour: left // 60, minute: left % 60, second: m.second, half: None, weekday: weekday(days(date.year, date.month, date.day)) }))
	}
}

## Rounded down.
floor : I64, I64 -> I64
floor = |a, b| if (a < 0) -((b - 1 - a) // b) else a // b

## How many days a date is after the first of March of the year 0.
days : I64, I64, I64 -> I64
days = |year, month, day| {
	y = if (month <= 2) year - 1 else year
	era = floor(y, 400)
	in_era = y - era * 400
	in_year = (153 * ((month + 9) % 12) + 2) // 5 + day - 1
	era * 146097 + in_era * 365 + in_era // 4 - in_era // 100 + in_year
}

date_of : I64 -> { year : I64, month : I64, day : I64 }
date_of = |n| {
	era = floor(n, 146097)
	d = n - era * 146097
	y = (d - d // 1460 + d // 36524 - d // 146096) // 365
	in_year = d - (365 * y + y // 4 - y // 100)
	m = (5 * in_year + 2) // 153
	month = if (m < 10) m + 3 else m - 9
	{ year: y + era * 400 + (if (month <= 2) 1 else 0), month, day: in_year - (153 * m + 2) // 5 + 1 }
}

## From Sunday, which is 0.
weekday : I64 -> I64
weekday = |n| {
	d = n + 3
	d - floor(d, 7) * 7
}

weekdays : List(Str)
weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

months : List(Str)
months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

read : List(U8), List(U8), Moment -> Try(Moment, [Other])
read = |format, text, m| match format {
	[] => if (text.is_empty()) Ok(m) else Err(Other)
	['Y', .. as rest] => number(text, 4, 0, 9999, |n, left| read(rest, left, { ..m, year: n }))
	['m', .. as rest] => number(text, 2, 1, 12, |n, left| read(rest, left, { ..m, month: n }))
	['d', .. as rest] => number(text, 2, 1, 31, |n, left| read(rest, left, { ..m, day: n }))
	['H', .. as rest] => number(text, 2, 0, 23, |n, left| read(rest, left, { ..m, hour: n }))
	['M', .. as rest] => number(text, 2, 0, 59, |n, left| read(rest, left, { ..m, minute: n }))
	['S', .. as rest] => number(text, 2, 0, 59, |n, left| read(rest, left, { ..m, second: n }))
	['I', .. as rest] => number(text, if (text.get(1) == Ok(':')) 1 else 2, 1, 12, |n, left| read(rest, left, { ..m, hour: n }))
	['a', .. as rest] => name(text, weekdays, |n, left| read(rest, left, { ..m, weekday: n }))
	['b', .. as rest] => name(text, months, |n, left| read(rest, left, { ..m, month: n + 1 }))
	['p', .. as rest] => name(text, ["AM", "PM"], |n, left| read(rest, left, { ..m, half: if (n == 0) Morning else Evening }))
	['P', .. as rest] => name(text, ["am", "pm"], |n, left| read(rest, left, { ..m, half: if (n == 0) Morning else Evening }))
	[other, .. as rest] => if (text.first() == Ok(other)) read(rest, text.drop_first(1), m) else Err(Other)
}

number : List(U8), U64, I64, I64, (I64, List(U8) -> Try(Moment, [Other])) -> Try(Moment, [Other])
number = |text, size, least, most, then| {
	digits = text.take_first(size)
	n = digits.fold(0, |sum, b| sum * 10 + (b % 16).to_i64())
	if (digits.len() == size and digits.all(is_digit) and n >= least and n <= most) then(n, text.drop_first(size)) else Err(Other)
}

name : List(U8), List(Str), (I64, List(U8) -> Try(Moment, [Other])) -> Try(Moment, [Other])
name = |text, names, then| {
	var $i = 0
	var $found = Err(Other)
	for one in names {
		if text.starts_with(one.to_utf8()) {
			$found = then($i, text.drop_first(one.count_utf8_bytes()))
		}
		$i = $i + 1
	}
	$found
}

write : List(U8), Moment -> Str
write = |format, m| Str.join_with(
	format.map(
		|b| match b {
			'Y' => padded(m.year, 4)
			'm' => padded(m.month, 2)
			'd' => padded(m.day, 2)
			'H' => padded(m.hour, 2)
			'M' => padded(m.minute, 2)
			'S' => padded(m.second, 2)
			'I' => (if (m.hour % 12 == 0) 12 else m.hour % 12).to_str()
			'a' => weekdays.get(m.weekday.to_u64_wrap()) ?? ""
			'b' => months.get((m.month - 1).to_u64_wrap()) ?? ""
			'p' => if (m.hour < 12) "AM" else "PM"
			'P' => if (m.hour < 12) "am" else "pm"
			_ => Str.from_utf8_lossy([b])
		},
	),
	"",
)

padded : I64, U64 -> Str
padded = |n, size| {
	text = n.to_str()
	have = text.count_utf8_bytes()
	if (have < size) "0".repeat(size - have).concat(text) else text
}

# These are Helix's own.
numbers : List((Str, I64, Str))
numbers = [
	("100", 1, "101"),
	("100", -1, "99"),
	("99", 1, "100"),
	("100", 1000, "1100"),
	("100", -1000, "-900"),
	("-1", 1, "0"),
	("-1", 2, "1"),
	("1", -1, "0"),
	("1", -2, "-1"),
	("0x0100", 1, "0x0101"),
	("0x0100", -1, "0x00ff"),
	("0x0001", -1, "0x0000"),
	("0x0000", -1, "0x0000"),
	("0xffffffffffffffff", 1, "0x10000000000000000"),
	("0xffffffffffffffff", 2, "0x10000000000000001"),
	("0xffffffffffffffff", -1, "0xfffffffffffffffe"),
	("0xABCDEF1234567890", 1, "0xABCDEF1234567891"),
	("0xabcdef1234567890", 1, "0xabcdef1234567891"),
	("0o0107", 1, "0o0110"),
	("0o0110", -1, "0o0107"),
	("0o0001", -1, "0o0000"),
	("0o7777", 1, "0o10000"),
	("0o1000", -1, "0o0777"),
	("0o0107", 10, "0o0121"),
	("0o0000", -1, "0o0000"),
	("0o1777777777777777777777", 1, "0o2000000000000000000000"),
	("0o1777777777777777777777", 2, "0o2000000000000000000001"),
	("0o1777777777777777777777", -1, "0o1777777777777777777776"),
	("0b00000100", 1, "0b00000101"),
	("0b00000100", -1, "0b00000011"),
	("0b00000100", 2, "0b00000110"),
	("0b00000100", -2, "0b00000010"),
	("0b00000001", -1, "0b00000000"),
	("0b00111111", 10, "0b01001001"),
	("0b11111111", 1, "0b100000000"),
	("0b10000000", -1, "0b01111111"),
	("0b0000", -1, "0b0000"),
	("0b1111111111111111111111111111111111111111111111111111111111111111", 1, "0b10000000000000000000000000000000000000000000000000000000000000000"),
	("0b1111111111111111111111111111111111111111111111111111111111111111", 2, "0b10000000000000000000000000000000000000000000000000000000000000001"),
	("0b1111111111111111111111111111111111111111111111111111111111111111", -1, "0b1111111111111111111111111111111111111111111111111111111111111110"),
	("999_999", 1, "1_000_000"),
	("1_000_000", -1, "999_999"),
	("-999_999", -1, "-1_000_000"),
	("0x0000_0000_0001", 8589869056, "0x0001_ffff_0001"),
	("0x0000_0000", -1, "0x0000_0000"),
	("0x0000_0000_0000", -1, "0x0000_0000_0000"),
	("0b01111111_11111111", 1, "0b10000000_00000000"),
	("0b11111111_11111111", 1, "0b1_00000000_00000000"),
]

expect numbers.keep_if(|(text, amount, wanted)| add(text, amount) != Ok(wanted)) == []

dates : List((Str, I64, Str))
dates = [
	("2020-02-28", 1, "2020-02-29"),
	("2020-02-29", 1, "2020-03-01"),
	("2020-01-31", 1, "2020-02-01"),
	("2020-01-20", 1, "2020-01-21"),
	("2021-01-01", -1, "2020-12-31"),
	("2021-01-31", -2, "2021-01-29"),
	("2020-02-28", 1, "2020-02-29"),
	("2021-02-28", 1, "2021-03-01"),
	("2021-03-01", -1, "2021-02-28"),
	("2020-02-29", -1, "2020-02-28"),
	("2020-02-20", -1, "2020-02-19"),
	("2021-03-01", -1, "2021-02-28"),
	("1980/12/21", 100, "1981/03/31"),
	("1980/12/21", -100, "1980/09/12"),
	("1980/12/21", 1000, "1983/09/17"),
	("1980/12/21", -1000, "1978/03/27"),
	("2021-11-24 07:12:23", 1, "2021-11-24 07:13:23"),
	("2021-11-24 07:12", 1, "2021-11-24 07:13"),
	("Wed Nov 24 2021", 1, "Thu Nov 25 2021"),
	("24-Nov-2021", 1, "25-Nov-2021"),
	("2021 Nov 24", 1, "2021 Nov 25"),
	("Nov 24, 2021", 1, "Nov 25, 2021"),
	("7:21:53 am", 1, "7:22:53 am"),
	("7:21:53 AM", 1, "7:22:53 AM"),
	("7:21 am", 1, "7:22 am"),
	("23:24:23", 1, "23:25:23"),
	("23:24", 1, "23:25"),
	("23:59", 1, "00:00"),
	("23:59:59", 1, "00:00:59"),
]

expect dates.keep_if(|(text, amount, wanted)| add_to_date(text, amount) != Ok(wanted)) == []

expect ["0000-00-00", "1980-2-21", "1980-12-1", "12345", "2020-02-30", "1999-12-32", "19-12-32", "1-2-3", "0000/00/00", "1980/2/21", "1980/12/1", "2020/02/30", "1999/12/32", "19/12/32", "1/2/3", "123:456:789", "11:61", "2021-55-12 08:12:54"].keep_if(|text| add_to_date(text, 1) != Err(NotADate)) == []

expect ["9_", "_9", "_9_", "", "-", "0x", "0xg", "0b2", "1.5", "a", "+1", "--1", "-_1"].keep_if(|text| add(text, 1) != Err(NotANumber)) == []

# It makes no difference which way a number is added.
expect ["0", "-0", "1", "-1", "9", "-9", "10", "-10", "99", "100", "-100", "007", "-007", "+1", "999999999999999999", "-999999999999999999", "1000000000000000000", "-1000000000000000000", "9223372036854775807", "-9223372036854775808"].keep_if(|text| [0, 1, -1, 9, -10, 101, 1000000000000, -1000000000000].any(|amount| add(text, amount) != add_digits(text, amount))) == []
expect add("0_001", 1) == Ok("0_002")
expect add("-001", 2) == Ok("001")
expect add("001", -2) == Ok("-001")
expect add("1__0", 1) == Ok("1__1")
expect add("99_99_9", 1) == Ok("1_00_00_0")
expect add("1000_000", 1) == Ok("1000_001")
expect add_to_date("12:59 pm", 1) == Ok("1:00 pm")
expect add_to_date("11:59 pm", 1) == Ok("12:00 am")
expect add_to_date("12:00 am", -1) == Ok("11:59 pm")
expect add_to_date("0000-01-01", -1) == Err(NotADate)
expect add_to_date("2000-02-29 23:59", 1) == Ok("2000-03-01 00:00")
expect add_to_date("Tue Nov 24 2021", 1) == Err(NotADate)

## `text` after adding 1, with a cursor on each of these bytes.
at : Str, List(U64) -> Str
at = |text, cursors| match run({ ..Editor.on_lines(text.split_on("\n")), selections: cursors.map(|from| { from, to: from + 1, back: Bool.False }) }, 1) {
	[Change(edits), Select(_)] => Editor.after(text, edits)
	_ => "nothing"
}

expect at("a 199 b", [3]) == "a 200 b"
expect at("a 199 b", [2, 3, 4]) == "a 200 b"
expect at("a 199 b", [1]) == "nothing"
expect at("a199b", [0]) == "nothing"
expect at("a199b", [3]) == "a200b"
expect at("a_199_b", [3]) == "a_200_b"
expect at("x = -1", [5]) == "x = 0"
expect at("x-1 (2)-1", [2, 8]) == "x-2 (2)-2"
expect at("é0xfF;", [3]) == "é0x100;"
expect at("1\n\n22\n3", [0, 3, 6]) == "2\n\n23\n4"
expect at("2020-02-28", [9]) == "2020-02-29"

expect ["0x1;", "0x1 0x2", "0x1\n"].map(|text| at(text, [3])) == ["nothing", "nothing", "nothing"]
expect at("0x1;", [0, 3]) == "0x2;"

## `text` after adding to what's selected, from where up to where.
selected : Str, I64, List((U64, U64)) -> Str
selected = |text, amount, places| match run({ ..Editor.on_lines([text]), arg: amount.to_str(), selections: places.map(|(from, to)| { from, to, back: Bool.False }) }, 1) {
	[Change(edits), Select(_)] => Editor.after(text, edits)
	[Status(why)] => why
	_ => "nothing"
}

# A cursor doesn't reach into the selection before it.
expect selected("123", 1, [(0, 2), (2, 3)]) == "133"
expect selected(" -100", 100, [(0, 4), (4, 5)]) == "there's no number there"
expect selected("1", -9223372036854775808, [(0, 1)]) == "by how much? -9223372036854775808 isn't a number for that"

expect run({ ..Editor.on_lines(["9 9 a 9"]), register: "#", count: 2, selections: [{ from: 0, to: 1, back: Bool.True }, { from: 2, to: 3, back: Bool.False }, { from: 4, to: 5, back: Bool.True }, { from: 6, to: 7, back: Bool.False }] }, 1) == [
	Change([{ from: 0, to: 1, text: "11" }, { from: 2, to: 3, text: "12" }, { from: 6, to: 7, text: "14" }]),
	Select([{ from: 0, to: 2, back: Bool.False }, { from: 3, to: 5, back: Bool.False }, { from: 6, to: 7, back: Bool.True }, { from: 8, to: 10, back: Bool.False }]),
]
