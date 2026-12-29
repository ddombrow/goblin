Syntax := [].{

	## What a piece of text is. The editor picks the colours.
	Tone : [Plain, Comment, Keyword, Text, Constant, Function, Type, Attribute, Special]

	## The next `len` bytes of the line.
	Span : { len : U64, tone : Tone }

	## Something in the text, from the byte `from` up to `to`.
	Part : { from : U64, to : U64, is : Is }

	## `Named` and `Mark` are what the text consists of: a word, a call, a whole definition. Brackets, commas and the like
	## are a `Mark`, which some keys pass over.
	##
	## The others say more about places, whether or not there's a part there. `All` of a function and the like is what `ma`
	## selects, and `Inside` is for `mi`. A `Text` is a string or a comment, where brackets aren't code, and `Code` is where
	## they are again in one.
	Is : [Named, Mark, All(Kind), Inside(Kind), Text, Code]

	## `All` of an argument has the comma after it.
	Kind : [Function, Type, Argument, Comment, Test, Entry]

	## What a part is, for the editor. A kind goes by its key.
	name : Is -> Str
	name = |is| match is {
		Named => "named"
		Mark => "mark"
		Text => "text"
		Code => "code"
		All(kind) => "+${key(kind)}"
		Inside(kind) => "-${key(kind)}"
	}

	key : Kind -> Str
	key = |kind| match kind {
		Function => "f"
		Type => "t"
		Argument => "a"
		Comment => "c"
		Test => "T"
		Entry => "e"
	}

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
