platform ""
	requires {
		commands : List(Editor.Command),
		run : Editor.Context -> List(Editor.Action)
	}
	exposes [Editor]
	packages {}
	provides {
		"goblin_commands": commands_for_host,
		"goblin_run": run_for_host,
	}
	# Blood does the linking: see ../host.
	targets: {
		x64musl: { inputs: [app], output: Archive },
		arm64musl: { inputs: [app], output: Archive },
		x64mac: { inputs: [app], output: Archive },
		arm64mac: { inputs: [app], output: Archive },
	}

import Editor

commands_for_host : {} -> List(Str)
commands_for_host = |{}| commands.map(|command| match command {
	OnSelections(name) => "selections ${name}"
	OnLines(name) => "lines ${name}"
})

# The editor and the plugin only ever pass each other a list of strings. Here is where that
# becomes the types plugins see.
run_for_host : List(Str) -> List(Str)
run_for_host = |input| match input {
	[command, arg, path, .. as texts] =>
		run({ command, arg, path, texts }).map(encode).join()
	_ => []
}

encode : Editor.Action -> List(Str)
encode = |action| match action {
	Replace(texts) => ["replace", texts.len().to_str()].concat(texts)
	Insert(text) => ["insert", "1", text]
	Status(text) => ["status", "1", text]
}
