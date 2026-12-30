app [commands] { pf: platform "platform/main.roc" }

import pf.Editor
import pf.Comments

## `:reflow 80` breaks the selected lines again so that they fill 80 columns, which is also what they get without a
## number. Only the blanks between words change. Blank lines keep paragraphs apart, and comments stay comments. Unlike in
## Helix, code right before or after a comment isn't made part of it.
commands : List(Editor.Command)
commands = [{ name: "reflow", doc: "Break lines again to fit a width", gets: Lines, run }]

run : Editor.Context -> List(Editor.Action)
run = |c| {
	width = if (c.arg.is_empty()) 80 else U64.from_str(c.arg) ?? 0
	if width == 0 {
		[Status("how wide? ${c.arg} isn't a number of columns")]
	} else {
		[Change(paragraphs(c).map(|lines| fill(lines, c, width)).join())]
	}
}

## A line of a paragraph: what's before its text, which starts at the byte `at` of the file.
Line : { before : Str, marker : Str, at : U64, text : Str, line : U64 }

paragraphs : Editor.Context -> List(List(Line))
paragraphs = |c| {
	marks = Comments.line_marks(c)
	var $all = []
	var $now = []
	var $marker = ""
	var $next = 0
	for t in c.texts {
		marker = Comments.marker(t.text, marks)
		before = Str.from_utf8_lossy(t.text.to_utf8().take_first(blanks(t.text)))
		start = before.count_utf8_bytes() + marker.count_utf8_bytes()
		text = Str.from_utf8_lossy(t.text.to_utf8().drop_first(start))
		is_blank = blanks(text) == text.count_utf8_bytes()
		if !$now.is_empty() and (is_blank or t.line != $next or marker != $marker) {
			$all = $all.append($now)
			$now = []
		}
		if !is_blank {
			$now = $now.append({ before, marker, at: t.from + start, text, line: t.line })
			$marker = marker
			$next = t.line + 1
		}
	}
	if ($now.is_empty()) $all else $all.append($now)
}

## How many bytes of spaces and tabs it starts with. Others, such as a no-break space, are part of a word.
blanks : Str -> U64
blanks = |text| text.to_utf8().fold_until(0, |n, b| if (b == ' ' or b == '\t') Continue(n + 1) else Break(n))

Word : { from : U64, to : U64, width : U64 }

words : Line -> List(Word)
words = |line| {
	var $out = []
	var $from = line.at
	for text in line.text.replace_each("\t", " ").split_on(" ") {
		to = $from + text.count_utf8_bytes()
		$out = if (text.is_empty()) $out else $out.append({ from: $from, to, width: width_of(text, 0, 1) })
		$from = to + 1
	}
	$out
}

fill : List(Line), Editor.Context, U64 -> List(Editor.Edit)
fill = |lines, c, width| {
	first = lines.first() ?? { before: "", marker: "", at: 0, text: "", line: 0 }
	start = "${first.before}${first.marker}${if (first.marker.is_empty()) "" else " "}"
	indent = width_of(start, 0, c.tab)
	var $edits = []
	var $end = 0
	var $column = 0
	for word in lines.map(words).join() {
		if $column == 0 {
			# The first line keeps any more blanks it has before its text.
			$column = width_of("${first.before}${first.marker}${Str.from_utf8_lossy(first.text.to_utf8().take_first(blanks(first.text)))}", 0, c.tab) + word.width
		} else if $column + 1 + word.width > width {
			$edits = $edits.append({ from: $end, to: word.from, text: "${c.eol}${start}" })
			$column = indent + word.width
		} else {
			$edits = $edits.append({ from: $end, to: word.from, text: " " })
			$column = $column + 1 + word.width
		}
		$end = word.to
	}
	$edits
}

## How many columns `text` takes, from the column `start`.
width_of : Str, U64, U64 -> U64
width_of = |text, start, tab| {
	bytes = text.to_utf8()
	var $column = start
	var $i = 0
	while $i < bytes.len() {
		b = bytes.get($i) ?? 0
		size = if (b < 0x80) 1 else if (b < 0xE0) 2 else if (b < 0xF0) 3 else 4
		if b == '\t' {
			$column = $column + tab - $column % (if (tab == 0) 1 else tab)
		} else {
			$column = $column + (if (b < 0x80) 1 else columns(bytes, $i, size))
		}
		$i = $i + size
	}
	$column - start
}

## A character's columns: none for accents that go on the one before, and two for East Asian ones and emoji.
columns : List(U8), U64, U64 -> U64
columns = |bytes, i, size| {
	low = |k| ((bytes.get(i + k) ?? 0) % 64).to_u32()
	b = (bytes.get(i) ?? 0).to_u32()
	code = if (size == 2) (b % 32) * 64 + low(1) else if (size == 3) ((b % 16) * 64 + low(1)) * 64 + low(2) else (((b % 8) * 64 + low(1)) * 64 + low(2)) * 64 + low(3)
	within = |ranges| ranges.any(|(from, to)| code >= from and code <= to)
	if within([(0x300, 0x36F), (0x200B, 0x200F), (0x20D0, 0x20FF), (0xFE00, 0xFE0F)]) {
		0
	} else if within([(0x1100, 0x115F), (0x2E80, 0x303E), (0x3041, 0xA4CF), (0xAC00, 0xD7A3), (0xF900, 0xFAFF), (0xFE30, 0xFE6F), (0xFF00, 0xFF60), (0xFFE0, 0xFFE6), (0x1F300, 0x1F64F), (0x1F680, 0x1F6FF), (0x1F900, 0x1F9FF), (0x20000, 0x3FFFD)]) {
		2
	} else {
		1
	}
}

reflowed : Str, Str, Str -> Str
reflowed = |path, width, text| match run({ ..Editor.on_lines(text.split_on("\n")), path, arg: width, comment: { line: if (path.ends_with(".c")) ["//", "///"] else [], open: "", close: "" } }) {
	[Change(edits)] => Editor.after(text, edits)
	[Status(why)] => why
	_ => ""
}

# These are Helix's own.
expect reflowed("a.txt", "20", "the quick brown fox jumps over the lazy dog") == "the quick brown fox\njumps over the lazy\ndog"
expect reflowed("a.c", "30", "// this is a long comment that will need to be wrapped onto lines") == "// this is a long comment that\n// will need to be wrapped\n// onto lines"
expect reflowed("a.c", "30", "/// doc comment that should wrap and keep the triple slash marker") == "/// doc comment that should\n/// wrap and keep the triple\n/// slash marker"
expect reflowed("a.c", "20", "\t// alpha beta gamma delta") == "\t// alpha beta\n\t// gamma delta"
expect reflowed("", "", "first paragraph here\n\nsecond paragraph here") == "first paragraph here\n\nsecond paragraph here"
expect reflowed("", "7", "aaa bbb ccc\n\nddd eee fff") == "aaa bbb\nccc\n\nddd eee\nfff"
expect reflowed("", "", "short\nlines\nthat\nshould\njoin") == "short lines that should join"
expect reflowed("", "10", "short superlongwordthatexceedswidth short") == "short\nsuperlongwordthatexceedswidth\nshort"
expect reflowed("a.c", "", "// first para of comment\n//\n// second para of comment") == "// first para of comment\n//\n// second para of comment"

expect reflowed("a.c", "", "// a\n// b\nint c;\n// d") == "// a b\nint c;\n// d"
expect reflowed("", "", "  a \t b\n c  ") == "  a b c  "
expect reflowed("", "9", "日本 日本 é́é 日") == "日本 日本\né́é 日"
expect reflowed("", "x", "a") == "how wide? x isn't a number of columns"
expect run({ ..Editor.on_lines(["a", "b"]), texts: [{ from: 0, line: 0, text: "a" }, { from: 4, line: 2, text: "b" }] }) == [Change([])]
expect run({ ..Editor.on_lines([]), eol: "\r\n", arg: "1", texts: [{ from: 5, line: 0, text: "a b" }] }) == [Change([{ from: 6, to: 7, text: "\r\n" }])]

expect reflowed("a.c", "13", "//    one two three") == "//    one two\n// three"
expect reflowed("a.c", "12", "//    one two three") == "//    one\n// two three"
# A no-break space isn't indentation, so this is no comment.
expect reflowed("a.c", "8", "\u(a0)// a b c d") == "\u(a0)// a b\nc d"
expect reflowed("a.c", "8", "\u(2003)// a b c d") == "\u(2003)// a b\nc d"
expect ["a.txt", ""].map(|path| reflowed(path, "8", "# a b c d e")) == ["# a b c\nd e", "# a b c\nd e"]
expect ["go", "dir/c", "Makefile", "a.py"].map(|path| reflowed(path, "8", "# a b c d e")) == List.repeat("# a b c\n# d e", 4)
# There are no comments to the end of the line in Markdown, so `#` is something else.
expect match run({ ..Editor.on_lines(["# a b c d"]), path: "a.md", arg: "8", comment: { line: [], open: "<!--", close: "-->" } }) {
	[Change(edits)] => Editor.after("# a b c d", edits) == "# a b c\nd"
	_ => False
}
