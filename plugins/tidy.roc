app [commands] { pf: platform "platform/main.roc" }

import pf.Editor

## Select some text in goblin and type `:sort`, `:shout` or `:surround <<`. `:trim` needs nothing selected.
commands : List(Editor.Command)
commands = [
	{ name: "sort", doc: "Sort the lines in each selection", gets: Selections, run: |c| [Replace(c.texts.map(|t| sort_lines(t.text))), Status("sorted")] },
	{ name: "shout", doc: "Put the selections in capitals", gets: Selections, run: |c| [Replace(c.texts.map(|t| t.text.with_ascii_uppercased()))] },
	{ name: "surround", doc: "Put the same text before and after each selection", gets: Selections, run: surround },
	{ name: "trim", doc: "Take the spaces off the ends of all lines", gets: Everything, run: trim },
]

surround : Editor.Context -> List(Editor.Action)
surround = |c| [Replace(c.texts.map(|t| "${c.arg}${t.text}${c.arg}"))]

trim : Editor.Context -> List(Editor.Action)
trim = |c| {
	var $edits = []
	var $at = 0
	for whole in (c.texts.first() ?? { from: 0, line: 0, text: "" }).text.split_on("\n") {
		line = whole.drop_suffix("\r")
		size = line.count_utf8_bytes()
		blanks = blanks_after(line.to_utf8())
		$edits = if (blanks > 0) $edits.append({ from: $at + size - blanks, to: $at + size, text: "" }) else $edits
		$at = $at + whole.count_utf8_bytes() + 1
	}
	edits = $edits
	if (edits.is_empty()) [Status("no spaces to take off")] else [Change(edits), Status("trimmed ${edits.len().to_str()} lines")]
}

blanks_after : List(U8) -> U64
blanks_after = |bytes| {
	var $n = 0
	while $n < bytes.len() and is_blank(bytes.get(bytes.len() - $n - 1) ?? 0) {
		$n = $n + 1
	}
	$n
}

is_blank : U8 -> Bool
is_blank = |byte| byte == ' ' or byte == '\t'

sort_lines : Str -> Str
sort_lines = |text| {
	eol = if (text.contains("\r\n")) "\r\n" else "\n"
	ending = if (text.ends_with(eol)) eol else ""
	lines = text.drop_suffix(ending).split_on(eol)
	Str.join_with(lines.sort_with(|a, b| compare(a.to_utf8(), b.to_utf8(), 0)), eol).concat(ending)
}

compare : List(U8), List(U8), U64 -> [Before, Same, After]
compare = |a, b, at| match (a.get(at), b.get(at)) {
	(Ok(x), Ok(y)) => if (x < y) Before else if (x > y) After else compare(a, b, at + 1)
	(Err(_), Ok(_)) => Before
	(Ok(_), Err(_)) => After
	_ => Same
}

expect sort_lines("b\na\n") == "a\nb\n"
expect sort_lines("b\na") == "a\nb"
expect sort_lines("b\r\na") == "a\r\nb"
expect sort_lines("ab\na\n\n") == "\na\nab\n"
expect surround({ ..Editor.on_lines(["a", "b"]), arg: "*" }) == [Replace(["*a*", "*b*"])]

trimmed : Str -> Str
trimmed = |text| match trim(Editor.on_lines([text])) {
	[Change(edits), ..] => Editor.after(text, edits)
	_ => "nothing"
}

expect trimmed("a \n b\t \r\n\n  \né  ") == "a\n b\r\n\n\né"
expect trimmed("a\n b") == "nothing"
