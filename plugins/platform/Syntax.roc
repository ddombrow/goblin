Syntax := [].{

	## What a piece of text is. The editor picks the colours.
	Tone : [Plain, Comment, Keyword, Text, Constant, Function, Type, Attribute, Special]

	## The next `len` bytes of the line.
	Span : { len : U64, tone : Tone }

	## Something the text consists of, from the byte `from` up to `to`: a word, a call, a whole definition. `named` is
	## False for brackets, commas and the like, which some keys pass over.
	Part : { from : U64, to : U64, named : Bool }

	## What the editor asked for, and the answer: a letter for every byte of each line.
	colours : List(Str), (Str -> List(Span)) -> List(Str)
	colours = |lines, highlight| lines.map(|line| Str.from_utf8_lossy(highlight(line).fold([], |out, span| out.concat(List.repeat(letter(span.tone), span.len)))))

	letter : Tone -> U8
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
}
