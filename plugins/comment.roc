app [commands, run] { pf: platform "platform/main.roc" }

import pf.Editor

## `:comment` turns line comments on or off for every line you have selected, or just the
## cursor's. As in Helix, one line without a comment means they all get one, and blank lines are
## left alone. `:comment --` uses `--` whatever the file is. Also on Ctrl-c and Space c.
commands : List(Editor.Command)
commands = [OnLines("comment")]

run : Editor.Context -> List(Editor.Action)
run = |ctx| {
	style = if ctx.arg.is_empty() style_of(ctx.path) else { open: ctx.arg, close: "" }
	used = ctx.texts.keep_if(|line| !is_blank(line))
	if used.is_empty() {
		[Status("nothing to comment")]
	} else if used.all(|line| is_commented(line, style)) {
		[Replace(remove(ctx.texts, style))]
	} else if !style.close.is_empty() and used.any(|line| line.contains(style.close)) {
		[Status("can't: there is already a ${style.close} in there")]
	} else {
		[Replace(add(ctx.texts, style))]
	}
}

## What goes before a line, and after it if the language has no line comments.
Style : { open : Str, close : Str }

style_of : Str -> Style
style_of = |path| {
	name = path.split_on("/").last() ?? path
	ending = name.split_on(".").last() ?? ""
	match ending {
		"blood" | "c" | "h" | "cc" | "cpp" | "hpp" | "go" | "rs" | "zig" | "java" | "kt" | "swift" | "cs" | "scala" | "dart" | "php" => slashes
		"js" | "mjs" | "cjs" | "jsx" | "ts" | "tsx" | "json" | "jsonc" | "scss" | "proto" => slashes
		"lua" | "sql" | "hs" | "elm" => { open: "--", close: "" }
		"lisp" | "el" | "clj" | "scm" | "asm" | "ini" => { open: ";", close: "" }
		"tex" | "erl" => { open: "%", close: "" }
		"css" => { open: "/*", close: "*/" }
		"html" | "xml" | "svg" | "md" => { open: "<!--", close: "-->" }
		"ml" | "mli" => { open: "(*", close: "*)" }
		_ => { open: "#", close: "" }
	}
}

slashes : Style
slashes = { open: "//", close: "" }

is_blank : Str -> Bool
is_blank = |line| line.trim().is_empty()

is_commented : Str, Style -> Bool
is_commented = |line, style| {
	text = line.trim()
	text.starts_with(style.open) and text.drop_prefix(style.open).ends_with(style.close)
}

## How many spaces and tabs a line starts with. Other blanks count as text, as they're several bytes.
indent_of : Str -> U64
indent_of = |line| line.to_utf8().fold_until(0, |n, byte| if byte == ' ' or byte == '\t' Continue(n + 1) else Break(n))

## Comments start in the same column, that of the line furthest to the left.
add : List(Str), Style -> List(Str)
add = |lines, style| {
	column = lines.keep_if(|line| !is_blank(line)).fold(1000000, |least, line| if indent_of(line) < least indent_of(line) else least)
	end = if style.close.is_empty() "" else " ${style.close}"
	lines.map(|line| {
		kept = Str.from_utf8_lossy(line.to_utf8().take_first(column))
		if is_blank(line) line else "${kept}${style.open} ${line.drop_prefix(kept)}${end}"
	})
}

## Takes one space too, unless some line has none.
remove : List(Str), Style -> List(Str)
remove = |lines, style| {
	inside = |line| {
		text = line.trim_start()
		# Documentation comments go whole.
		open = if style.open == "//" and (text.starts_with("///") or text.starts_with("//!")) text.to_utf8().take_first(3) else style.open.to_utf8()
		rest = text.drop_prefix(Str.from_utf8_lossy(open))
		if style.close.is_empty() rest else rest.trim_end().drop_suffix(style.close)
	}
	spaced = lines.all(|line| is_blank(line) or is_blank(inside(line)) or inside(line).starts_with(" "))
	lines.map(|line| {
		text = if spaced inside(line).drop_prefix(" ") else inside(line)
		closed = if spaced and !style.close.is_empty() text.drop_suffix(" ") else text
		if is_blank(line) line else "${line.drop_suffix(line.trim_start())}${closed}"
	})
}

toggle : Str, List(Str) -> List(Editor.Action)
toggle = |path, texts| run({ command: "comment", arg: "", path, texts })

expect toggle("a.c", ["  a", "", "    b"]) == [Replace(["  // a", "", "  //   b"])]
expect toggle("a.c", ["  // a", "", "  //   b"]) == [Replace(["  a", "", "    b"])]
expect toggle("a.c", ["// a", "b"]) == [Replace(["// // a", "// b"])]
expect toggle("a.c", ["//a", "// b"]) == [Replace(["a", " b"])]
expect toggle("a.c", ["// a", "//", "// b"]) == [Replace(["a", "", "b"])]
expect toggle("a.blood", ["/// a"]) == [Replace(["a"])]
expect toggle("dir.c/Makefile", ["\ta"]) == [Replace(["\t# a"])]
expect toggle("a.css", ["  é {}"]) == [Replace(["  /* é {} */"])]
expect toggle("a.css", ["  /* é {} */"]) == [Replace(["  é {}"])]
expect toggle("a.css", ["a", "/* b */"]) == [Status("can't: there is already a */ in there")]
expect toggle("a.c", ["", "  "]) == [Status("nothing to comment")]
expect run({ command: "comment", arg: "--", path: "a.c", texts: ["x"] }) == [Replace(["-- x"])]
expect toggle("a.c", [" a", "  b", "\tc"]) == [Replace([" // a", " //  b", "\t// c"])]
expect toggle("a.c", [" a", " b"]) == [Replace(["//  a", "//  b"])]
