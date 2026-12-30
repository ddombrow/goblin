platform ""
	requires {
		extensions : List(Str),
		highlight : Str -> List(Syntax.Span)
	}
	exposes [Syntax]
	packages {}
	provides {
		"goblin_commands": extensions_for_host,
		"goblin_run": highlight_for_host,
	}
	# goblin's half, built by ../host/build.sh.
	targets: {
		inputs_dir: "targets/",
		x64musl: { inputs: ["rcrt1.o", "crti.o", "start.o", "libhost.a", app, "libc.a", "crtn.o"] },
		arm64musl: { inputs: ["rcrt1.o", "crti.o", "start.o", "libhost.a", app, "libc.a", "libgcc.a", "crtn.o"] },
		arm64mac: { inputs: ["start.o", "libhost.a", app] },
	}

import Syntax

extensions_for_host : {} -> List(Str)
extensions_for_host = |{}| extensions.map(|name| ["syntax", "1", name]).join()

# The first string is what the editor wants, which here is always colours.
highlight_for_host : List(Str) -> List(Str)
highlight_for_host = |input| Syntax.colours(input.drop_first(1), highlight)
