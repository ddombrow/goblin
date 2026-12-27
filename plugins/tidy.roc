app [commands, run] { pf: platform "platform/main.roc" }

import pf.Editor

## Select some text in goblin and type `:sort`, `:shout` or `:surround <<`.
commands : List(Editor.Command)
commands = [OnSelections("sort"), OnSelections("shout"), OnSelections("surround"), OnSelections("tidy-info")]

run : Editor.Context -> List(Editor.Action)
run = |ctx| match ctx.command {
	"sort" => [Replace(ctx.texts.map(sort_lines)), Status("sorted")]
	"shout" => [Replace(ctx.texts.map(|text| text.with_ascii_uppercased()))]
	"surround" => [Replace(ctx.texts.map(|text| "${ctx.arg}${text}${ctx.arg}"))]
	_ => [Status("${ctx.path}: ${ctx.texts.len().to_str()} selections")]
}

sort_lines : Str -> Str
sort_lines = |text| {
	ending = if text.ends_with("\n") "\n" else ""
	lines = text.drop_suffix("\n").split_on("\n")
	Str.join_with(lines.sort_with(|a, b| compare(a.to_utf8(), b.to_utf8(), 0)), "\n").concat(ending)
}

compare : List(U8), List(U8), U64 -> [Before, Same, After]
compare = |a, b, at| match (a.get(at), b.get(at)) {
	(Ok(x), Ok(y)) => if x < y Before else if x > y After else compare(a, b, at + 1)
	(Err(_), Ok(_)) => Before
	(Ok(_), Err(_)) => After
	_ => Same
}
