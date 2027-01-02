import Editor

Wire := [].{

	# The editor and the extension only ever pass each other a list of strings: a name, how many values it has, those, and then the
	# next name. Here is where that becomes the types extensions see. What isn't known here is passed over, so that a later goblin
	# can say more.
	offers : List(Editor.Command), List(Editor.Listener) -> List(Str)
	offers = |commands, listeners| {
		said = commands.map(|c| ["command", "3", c.name, gets(c.gets), c.doc]).join()
		said.concat(listeners.map(|l| ["listener", (l.on.len() + 1).to_str(), gets(l.gets)].concat(l.on.map(event_name))).join())
	}

	gets : Editor.Gets -> Str
	gets = |what| match what {
		Selections => "selections"
		Lines => "lines"
		Everything => "everything"
		Screen => "screen"
	}

	run : List(Editor.Command), List(Editor.Listener), List(Str) -> List(Str)
	run = |commands, listeners, input| {
		var $name = ""
		var $listener = ""
		var $c = { ..Editor.on_lines([]), selections: [] }
		var $rest = input
		while $rest.len() > 1 {
			what = $rest.get(0) ?? ""
			count = number($rest.get(1) ?? "")
			values = $rest.sublist({ start: 2, len: count })
			$rest = $rest.drop_first(2 + count)
			value = values.first() ?? ""
			match what {
				"command" => {
					$name = value
				}
				"listener" => {
					$listener = value
				}
				"event" => {
					$c = { ..$c, event: event_named(value) }
				}
				"mode" => {
					$c = { ..$c, mode: value }
				}
				"language" => {
					$c = { ..$c, language: value }
				}
				"branch" => {
					$c = { ..$c, branch: value }
				}
				"changes" => {
					$c = { ..$c, changes: pairs(values).map(|(from, to)| { from: number(from), to: number(to) }) }
				}
				"problems" => {
					$c = { ..$c, problems: pairs(pairs(values)).map(|((from, to), (error, text))| { from: number(from), to: number(to), text, error: error == "error" }) }
				}
				"memory" => {
					$c = { ..$c, memory: value }
				}
				"arg" => {
					$c = { ..$c, arg: value }
				}
				"path" => {
					$c = { ..$c, path: value }
				}
				"count" => {
					$c = { ..$c, count: number(value) }
				}
				"register" => {
					$c = { ..$c, register: value }
				}
				"eol" => {
					$c = { ..$c, eol: value }
				}
				"tab" => {
					$c = { ..$c, tab: number(value) }
				}
				"indent" => {
					$c = { ..$c, indent: value }
				}
				"comment" => {
					$c = { ..$c, comment: { line: values.drop_first(2), open: value, close: values.get(1) ?? "" } }
				}
				"selections" => {
					$c = { ..$c, selections: threes(values).map(|(from, to, facing)| { from: number(from), to: number(to), back: facing == "back" }) }
				}
				"texts" => {
					$c = { ..$c, texts: threes(values).map(|(from, line, text)| { from: number(from), line: number(line), text }) }
				}
				_ => {}
			}
		}
		name = $name
		context = $c
		if ($listener != "") {
			return match listeners.get(number($listener)) {
				Ok(listener) => (listener.run)(context).map(encode).join()
				Err(_) => []
			}
		}
		match commands.find_first(|command| command.name == name) {
			Ok(command) => (command.run)(context).map(encode).join()
			Err(_) => []
		}
	}

	number : Str -> U64
	number = |text| U64.from_str(text) ?? 0

	threes : List(Str) -> List((Str, Str, Str))
	threes = |values| {
		var $out = List.with_capacity(values.len() // 3)
		var $i = 0
		while $i + 2 < values.len() {
			$out = $out.append((values.get($i) ?? "", values.get($i + 1) ?? "", values.get($i + 2) ?? ""))
			$i = $i + 3
		}
		$out
	}

	pairs : List(a) -> List((a, a))
	pairs = |values| {
		var $out = List.with_capacity(values.len() // 2)
		var $rest = values
		while $rest.len() > 1 {
			match $rest {
				[a, b, ..] => {
					$out = $out.append((a, b))
				}
				_ => {}
			}
			$rest = $rest.drop_first(2)
		}
		$out
	}

	events : List(Editor.Event)
	events = [Opened, Closed, Left, Paused, Typed, Moved, ModeChanged, Ran, Saving, Saved, ProblemsChanged, ServerStarted, ServerStopped, SettingsChanged, FocusGained, FocusLost, BranchChanged, ChangesChanged]

	event_named : Str -> Editor.Event
	event_named = |name| events.find_first(|event| event_name(event) == name) ?? Asked

	event_name : Editor.Event -> Str
	event_name = |event| match event {
		Asked => "Asked"
		Opened => "Opened"
		Closed => "Closed"
		Left => "Left"
		Paused => "Paused"
		Typed => "Typed"
		Moved => "Moved"
		ModeChanged => "ModeChanged"
		Ran => "Ran"
		Saving => "Saving"
		Saved => "Saved"
		ProblemsChanged => "ProblemsChanged"
		ServerStarted => "ServerStarted"
		ServerStopped => "ServerStopped"
		SettingsChanged => "SettingsChanged"
		FocusGained => "FocusGained"
		FocusLost => "FocusLost"
		BranchChanged => "BranchChanged"
		ChangesChanged => "ChangesChanged"
	}

	encode : Editor.Action -> List(Str)
	encode = |action| match action {
		Change(edits) => with_threes("change", edits.map(|e| [e.from.to_str(), e.to.to_str(), e.text]))
		Replace(texts) => ["replace", texts.len().to_str()].concat(texts)
		Insert(text) => ["insert", "1", text]
		Select(list) => with_threes("select", list.map(|s| [s.from.to_str(), s.to.to_str(), if (s.back) "back" else ""]))
		Status(text) => ["status", "1", text]
		Notes(list) => ["notes", (list.len() * 4).to_str()].concat(list.map(|n| [n.from.to_str(), n.to.to_str(), if (n.error) "error" else "", n.text]).join())
		Show(text) => ["show", "1", text]
		Remember(text) => ["remember", "1", text]
	}

	with_threes : Str, List(List(Str)) -> List(Str)
	with_threes = |name, list| [name, (list.len() * 3).to_str()].concat(list.join())
}
