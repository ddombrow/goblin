Editor := [].{

	## What an extension's `commands` is a list of. `name` is what to type after `:`, and `doc` says in a few words what it does.
	Command : { name : Str, doc : Str, gets : Gets, run : Context -> List(Action) }

	## Which text a command is given: that of each selection, every line a selection touches (whole, but without its line
	## ending), the whole file as one, or the lines on the screen as one.
	Gets : [Selections, Lines, Everything, Screen]

	## What an extension's `listeners` is a list of. One runs by itself when something in `on` happens, and can't ask for a
	## Change, Replace, Insert or Select, but for a Change or a Replace when that's `Saving`. One that fails or takes too long
	## isn't run again until its file changes.
	Listener : { on : List(Event), gets : Gets, run : Context -> List(Action) }

	## What a listener can wait for. goblin tells it once no key has been pressed for a moment, and if the same has happened to a
	## file several times by then, that's one event.
	Event : [
		## None of these: it's a command, that you ran.
		Asked,
		## A file is shown for the first time, or the plugin is new.
		Opened,
		## `path` is the file's, and there's no text any more.
		Closed,
		## You went to another file. All you're told is about the one you left.
		Left,
		## The text has changed.
		Paused,
		## `arg` is what was typed in insert mode.
		Typed,
		## Something else is selected or on the screen.
		Moved,
		## `arg` is the mode before.
		ModeChanged,
		## `arg` is the names of the commands that keys and `:` ran, with a blank between them.
		Ran,
		## Before `:w` and the like write the file: the only one that can change the text.
		Saving,
		## Also by itself, as with `auto-save`.
		Saved,
		## The language server has found others.
		ProblemsChanged,
		## `arg` is the language server's name.
		ServerStarted,
		## The same.
		ServerStopped,
		## By `:config-reload` or `:set`.
		SettingsChanged,
		## You're back in goblin's terminal, if that tells goblin.
		FocusGained,
		## The other way round.
		FocusLost,
		## `arg` is the git branch before.
		BranchChanged,
		## Other lines differ from what git has.
		ChangesChanged,
	]

	## What the user ran, and on what. `count` is the number typed before a key, or 1, and `register` what followed `"`,
	## or `"`. `eol` is the file's line ending, `tab` how many columns a tab is, `indent` one level of indentation, and `comment` what comments look like.
	## `mode` is `normal`, `insert` or `select`. `language` and `branch` are empty if there's none. `changes` are the lines that
	## differ from git's, `problems` what the language server found, and `memory` what this extension asked goblin to remember.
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
		event : Event,
		mode : Str,
		language : Str,
		branch : Str,
		changes : List(Changed),
		problems : List(Note),
		memory : Str,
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

	## Something to say about what's from one byte of the file up to another. goblin shows it as it does the problems that a
	## language server finds, and it moves with the text.
	Note : { from : U64, to : U64, text : Str, error : Bool }

	## Lines from one up to another, counted from 0. They're the same if lines were taken out there.
	Changed : { from : U64, to : U64 }

	## Change: edits in any order, that don't overlap. Selections stay on the text they were on.
	## Replace: a new text for each of `texts`, in order. If those are the selections, the new ones are then selected.
	## Insert: the same text at every cursor.
	## Select: what to select. After a change these are places in the new text.
	## Status: a message at the bottom of the screen.
	##
	## All places are in the text the command was given, so there can only be one Change or Replace, before any Insert or
	## Select.
	##
	## The others replace what the same extension had there.
	## Notes: what it has to say about places in this file.
	## Show: a few words in the status line, as long as this file is there.
	## Remember: what it's told as `memory` from then on, up to 64 KB, until goblin ends.
	Action : [Change(List(Edit)), Replace(List(Str)), Insert(Str), Select(List(Selection)), Status(Str), Notes(List(Note)), Show(Str), Remember(Str)]

	## For tests: lines of text from the start of a file, with nothing selected.
	on_lines : List(Str) -> Context
	on_lines = |lines| {
		var $texts = []
		var $from = 0
		for text in lines {
			$texts = $texts.append({ from: $from, line: $texts.len(), text })
			$from = $from + text.count_utf8_bytes() + 1
		}
		{ arg: "", path: "", count: 1, register: "\"", eol: "\n", tab: 4, indent: "\t", comment: { line: [], open: "", close: "" }, selections: [], texts: $texts, event: Asked, mode: "normal", language: "", branch: "", changes: [], problems: [], memory: "" }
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
