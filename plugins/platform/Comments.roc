Comments := [].{

	## What goes before a line to make it a comment, and after it if the language has no line comments.
	Style : { open : Str, close : Str }

	## By a file's ending.
	style_of : Str -> Style
	style_of = |path| {
		name = path.split_on("/").last() ?? path
		# Without a dot there's none, even if the whole name looks like one.
		ending = if (name.contains(".")) name.split_on(".").last() ?? "" else ""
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

	## Whether a file is just text, where a `#` is no comment. So is one without a name.
	is_prose : Str -> Bool
	is_prose = |path| path.is_empty() or [".txt", ".text", ".rst", ".adoc", ".org"].any(|ending| path.ends_with(ending))

	## What a line starts with if it's a comment to its end, or nothing. Documentation comments have a longer one.
	marker : Str, Style -> Str
	marker = |line, style| {
		# Not `trim_start`, which also takes blanks that are several bytes.
		text = Str.from_utf8_lossy(line.to_utf8().drop_first(line.to_utf8().fold_until(0, |n, b| if (b == ' ' or b == '\t') Continue(n + 1) else Break(n))))
		if !style.close.is_empty() or !text.starts_with(style.open) {
			""
		} else {
			longer = if (style.open == "//") ["///", "//!"] else if (style.open == "#") ["##"] else []
			longer.find_first(|open| text.starts_with(open)) ?? style.open
		}
	}
}
