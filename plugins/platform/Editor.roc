Editor := [].{
	## What the user ran, and on what. `selections` is in document order.
	Context : { command : Str, arg : Str, path : Str, selections : List(Str) }

	## Replace: a new text for each selection, in order.
	## Insert: the same text at every cursor.
	## Status: a message at the bottom of the screen.
	Action : [Replace(List(Str)), Insert(Str), Status(Str)]
}
