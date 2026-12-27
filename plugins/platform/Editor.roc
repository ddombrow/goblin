Editor := [].{
	## A command, and what it gets: the text of each selection, or each line that a selection
	## touches (whole, but without its line ending).
	Command : [OnSelections(Str), OnLines(Str)]

	## What the user ran, and on what. `texts` is in document order.
	Context : { command : Str, arg : Str, path : Str, texts : List(Str) }

	## Replace: a new text for each of `texts`, in order.
	## Insert: the same text at every cursor.
	## Status: a message at the bottom of the screen.
	Action : [Replace(List(Str)), Insert(Str), Status(Str)]
}
