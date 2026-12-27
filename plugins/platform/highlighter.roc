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
extensions_for_host = |{}| extensions.map(|name| "syntax ${name}")

# Lines in, and for each a letter for every byte out.
highlight_for_host : List(Str) -> List(Str)
highlight_for_host = |lines| lines.map(|line| Str.from_utf8_lossy(highlight(line).fold([], |out, span| out.concat(List.repeat(letter(span.tone), span.len)))))

letter : Syntax.Tone -> U8
letter = |tone| match tone {
	Plain => '.'
	Comment => '#'
	Keyword => 'k'
	Text => 's'
	Constant => 'c'
	Function => 'f'
	Type => 't'
	Attribute => 'a'
	Special => '!'
}
