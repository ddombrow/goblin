platform ""
	requires {
		commands : List(Editor.Command)
	}
	exposes [Comments, Editor]
	packages {}
	provides {
		"goblin_commands": commands_for_host,
		"goblin_run": run_for_host,
	}
	# goblin's half, built by ../host/build.sh.
	targets: {
		inputs_dir: "targets/",
		x64musl: { inputs: ["rcrt1.o", "crti.o", "start.o", "libhost.a", app, "libc.a", "crtn.o"] },
		arm64musl: { inputs: ["rcrt1.o", "crti.o", "start.o", "libhost.a", app, "libc.a", "libgcc.a", "crtn.o"] },
		arm64mac: { inputs: ["start.o", "libhost.a", app] },
	}

import Editor
import Comments

# The editor and the extension only ever pass each other a list of strings: a name, how many values it has, those, and then the
# next name. Here is where that becomes the types extensions see. What isn't known here is passed over, so that a later goblin
# can say more.
commands_for_host : {} -> List(Str)
commands_for_host = |{}| commands.map(|c| ["command", "3", c.name, gets(c.gets), c.doc]).join()

gets : Editor.Gets -> Str
gets = |what| match what {
	Selections => "selections"
	Lines => "lines"
	Everything => "everything"
}

run_for_host : List(Str) -> List(Str)
run_for_host = |input| {
	var $name = ""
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

encode : Editor.Action -> List(Str)
encode = |action| match action {
	Change(edits) => with_threes("change", edits.map(|e| [e.from.to_str(), e.to.to_str(), e.text]))
	Replace(texts) => ["replace", texts.len().to_str()].concat(texts)
	Insert(text) => ["insert", "1", text]
	Select(list) => with_threes("select", list.map(|s| [s.from.to_str(), s.to.to_str(), if (s.back) "back" else ""]))
	Status(text) => ["status", "1", text]
}

with_threes : Str, List(List(Str)) -> List(Str)
with_threes = |name, list| [name, (list.len() * 3).to_str()].concat(list.join())
