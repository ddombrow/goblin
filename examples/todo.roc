app [commands, listeners] { pf: platform "platform/listener.roc" }

import pf.Editor

# Marks what's left to do in a file: each TODO and FIXME gets a note, which `]d` goes to, and the status line says how many there are.
# It's an example of a plugin that does something by itself. To have it, put it in ~/.config/goblin/plugins.
commands : List(Editor.Command)
commands = []

listeners : List(Editor.Listener)
listeners = [{ on: [Opened, Paused], gets: Everything, run: mark }]

mark : Editor.Context -> List(Editor.Action)
mark = |c| {
	found = c.texts.map(|t| notes_in(t.from, t.text)).join()
	[Notes(found), Show(if (found.is_empty()) "" else "${found.len().to_str()} to do")]
}

# A note for each word, which says what's after it on its line.
notes_in : U64, Str -> List(Editor.Note)
notes_in = |start, text| {
	var $notes = []
	var $at = start
	for line in text.split_on("\n") {
		for (word, error) in [("TODO", Bool.False), ("FIXME", Bool.True)] {
			pieces = line.split_on(word)
			match pieces.first() {
				Ok(before) if pieces.len() > 1 => {
					from = $at + before.count_utf8_bytes()
					$notes = $notes.append({ from, to: from + word.count_utf8_bytes(), text: "${word}${Str.join_with(pieces.drop_first(1), word).trim_end()}", error })
				}
				_ => {}
			}
		}
		$at = $at + line.count_utf8_bytes() + 1
	}
	$notes
}

expect notes_in(10, "a\né TODO: this\n") == [{ from: 15, to: 19, text: "TODO: this", error: Bool.False }]
expect notes_in(0, "FIXME") == [{ from: 0, to: 5, text: "FIXME", error: Bool.True }]
expect notes_in(0, "nothing\n") == []
expect mark({ ..Editor.on_lines(["x"]), event: Paused }) == [Notes([]), Show("")]
