Syntax := [].{
	## What a piece of text is. The editor picks the colours.
	Tone : [Plain, Comment, Keyword, Text, Constant, Function, Type, Attribute, Special]

	## The next `len` bytes of the line.
	Span : { len : U64, tone : Tone }
}
