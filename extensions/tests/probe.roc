app [commands] { pf: platform "platform/main.roc" }

import pf.Editor

# The commands of `probe.goblish`, which says what this is for.
commands : List(Editor.Command)
commands = [
	{ name: "tell", doc: "Says what it's told", gets: Selections, run: |c| [Status(told(c))] },
	{ name: "all", doc: "One of each action", gets: Lines, run: all },
	{ name: "nothing", doc: "", gets: Everything, run: |_| [] },
	{ name: "crash", doc: "", gets: Lines, run: |_| { crash "on purpose" } },
	{ name: "forever", doc: "", gets: Lines, run: |_| forever(0) },
]

told : Editor.Context -> Str
told = |c| {
	selections = c.selections.map(|s| "${s.from.to_str()}-${s.to.to_str()}${if (s.back) "back" else ""}")
	texts = c.texts.map(|t| "${t.from.to_str()}:${t.line.to_str()}:${t.text}")
	parts = [c.arg, c.path, c.count.to_str(), c.register, c.eol, c.tab.to_str(), c.indent, Str.join_with(c.comment.line, ","), c.comment.open, c.comment.close, Str.join_with(selections, ","), Str.join_with(texts, ",")]
	Str.join_with(parts, ";")
}

all : Editor.Context -> List(Editor.Action)
all = |_| [
	Change([{ from: 0, to: 1, text: "é" }, { from: 2, to: 2, text: "" }]),
	Replace(["a", "", "b\n"]),
	Insert("i"),
	Select([{ from: 1, to: 2, back: Bool.True }, { from: 3, to: 4, back: Bool.False }]),
	Status("s"),
]

forever : U64 -> List(Editor.Action)
forever = |n| {
	var $n = n
	while $n < 2 {
		$n = 1 - $n
	}
	[]
}
