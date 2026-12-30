Editor := [].{

	## What an extension's `commands` is a list of. `name` is what to type after `:`, and `doc` says in a few words what it does.
	Command : { name : Str, doc : Str, gets : Gets, run : Context -> List(Action) }

	## Which text a command is given: that of each selection, every line a selection touches (whole, but without its line
	## ending), or the whole file as one.
	Gets : [Selections, Lines, Everything]

	## What the user ran, and on what. `count` is the number typed before a key, or 1, and `register` what followed `"`,
	## or `"`. `eol` is the file's line ending, `tab` how many columns a tab is, `indent` one level of indentation, and `comment` what comments look like.
	Context : {
		arg : Str,
		path : Str,
		count : U64,
		register : Str,
		eol : Str,
		tab : U64,
		indent : Str,
		comment : Comment,
		selections : List(Selection),
		texts : List(Text),
	}

	## `line` is what can start a comment to the end of the line, the usual one first, and `open` and `close` go around
	## others. They're empty if the language has no such comments, or goblin doesn't know it.
	Comment : { line : List(Str), open : Str, close : Str }

	## From one byte of the file up to another. A cursor is a selection of one character. `back` is for one that was made
	## backwards, so that its cursor is at the start.
	Selection : { from : U64, to : U64, back : Bool }

	## Some of the file: the byte and the line it starts at, both counted from 0.
	Text : { from : U64, line : U64, text : Str }

	## Puts `text` in place of what's from one byte of the file up to another.
	Edit : { from : U64, to : U64, text : Str }

	## Change: edits in any order, that don't overlap. Selections stay on the text they were on.
	## Replace: a new text for each of `texts`, in order. If those are the selections, the new ones are then selected.
	## Insert: the same text at every cursor.
	## Select: what to select. After a change these are places in the new text.
	## Status: a message at the bottom of the screen.
	##
	## All places are in the text the command was given, so there can only be one Change or Replace, before any Insert or
	## Select.
	Action : [Change(List(Edit)), Replace(List(Str)), Insert(Str), Select(List(Selection)), Status(Str)]

	## For tests: lines of text from the start of a file, with nothing selected.
	on_lines : List(Str) -> Context
	on_lines = |lines| {
		var $texts = []
		var $from = 0
		for text in lines {
			$texts = $texts.append({ from: $from, line: $texts.len(), text })
			$from = $from + text.count_utf8_bytes() + 1
		}
		{ arg: "", path: "", count: 1, register: "\"", eol: "\n", tab: 4, indent: "\t", comment: { line: [], open: "", close: "" }, selections: [], texts: $texts }
	}

	## For tests: `text` after `edits`, which are in order.
	after : Str, List(Edit) -> Str
	after = |text, edits| {
		bytes = text.to_utf8()
		var $out = []
		var $at = 0
		for edit in edits {
			$out = $out.concat(bytes.sublist({ start: $at, len: edit.from - $at })).concat(edit.text.to_utf8())
			$at = edit.to
		}
		Str.from_utf8_lossy($out.concat(bytes.drop_first($at)))
	}
}
