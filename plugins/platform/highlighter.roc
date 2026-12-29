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
	# Blood does the linking: see ../host.
	targets: {
		x64musl: { inputs: [app], output: Archive },
		arm64musl: { inputs: [app], output: Archive },
		x64mac: { inputs: [app], output: Archive },
		arm64mac: { inputs: [app], output: Archive },
	}

import Syntax

extensions_for_host : {} -> List(Str)
extensions_for_host = |{}| extensions.map(|name| ["syntax", "1", name]).join()

# The first string is what the editor wants, which here is always colours.
highlight_for_host : List(Str) -> List(Str)
highlight_for_host = |input| Syntax.colours(input.drop_first(1), highlight)
