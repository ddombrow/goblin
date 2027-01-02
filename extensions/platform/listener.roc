platform ""
	requires {
		commands : List(Editor.Command),
		listeners : List(Editor.Listener)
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
import Wire

commands_for_host : {} -> List(Str)
commands_for_host = |{}| Wire.offers(commands, listeners)

run_for_host : List(Str) -> List(Str)
run_for_host = |input| Wire.run(commands, listeners, input)
