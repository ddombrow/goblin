import Editor

Comments := [].{

	## What can start a comment to the end of the line, the usual one first. Where goblin doesn't know the language it's `#`,
	## as in most small ones, unless the file is just text.
	line_marks : Editor.Context -> List(Str)
	line_marks = |c| if (!c.comment.line.is_empty() or !c.comment.open.is_empty() or is_prose(c.path)) c.comment.line else ["#"]

	## Whether a file is just text, where a `#` is no comment. So is one without a name.
	is_prose : Str -> Bool
	is_prose = |path| path.is_empty() or [".txt", ".text", ".rst", ".adoc", ".org"].any(|ending| path.ends_with(ending))

	## Which of `marks` a line starts with after its indentation, or nothing. The longest, as those of documentation often
	## start with that of another comment.
	marker : Str, List(Str) -> Str
	marker = |line, marks| {
		# Not `trim_start`, which also takes blanks that are several bytes.
		text = Str.from_utf8_lossy(line.to_utf8().drop_first(line.to_utf8().fold_until(0, |n, b| if (b == ' ' or b == '\t') Continue(n + 1) else Break(n))))
		marks.fold("", |best, mark| if (mark.count_utf8_bytes() > best.count_utf8_bytes() and text.starts_with(mark)) mark else best)
	}
}
