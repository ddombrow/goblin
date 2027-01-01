app [extensions, highlight, parts] { pf: platform "platform/language.roc" }

import pf.Syntax

# The language of `probe.goblish`, which says what this is for.
extensions : List(Str)
extensions = ["probe", "prb"]

highlight : Str -> List(Syntax.Span)
highlight = |line| line.to_utf8().map(|byte| { len: 1, tone: tone(byte) })

tone : U8 -> Syntax.Tone
tone = |byte| match byte {
	'#' => Comment
	'k' => Keyword
	's' => Text
	'c' => Constant
	'f' => Function
	't' => Type
	'a' => Attribute
	'!' => Special
	_ => Plain
}

parts : Str -> List(Syntax.Part)
parts = |text| {
	kinds = [Function, Type, Argument, Comment, Test, Entry]
	all = [Named, Mark, Text, Code].concat(kinds.map(|k| All(k))).concat(kinds.map(|k| Inside(k)))
	all.map_with_index(|is, i| { from: i, to: text.count_utf8_bytes(), is })
}
