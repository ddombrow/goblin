# goblin

A modal terminal editor with Helix's keys, written in [Blood](https://github.com/anomalyco/blood), with plugins in
[Roc](https://roc-lang.org).

```sh
./build.sh            # the editor and the plugins
./build.sh test       # and run all the tests
./build.sh install    # and link them into ~/.local/bin and ~/.config/goblin/plugins
./goblin FILE         # to run it without installing
```

This needs Blood 0.0.25 in `.tools/blood`, and `roc` and `clang`. The first build downloads a few Blood packages.
`./blood build goblin.main -o goblin` builds just the editor, and `plugins/build.sh comment.roc` just one plugin.

Plugins are the `.plugin` files in `$GOBLIN_PLUGINS` if that's set, else in `~/.config/goblin/plugins`, else in
`plugins/build` beside the program.

## What works

Selections, motions, editing, registers, undo and insert mode follow Helix, and are checked against Helix's own
integration tests. `src/keymap.blood` lists every key. Not there yet: search and regex selection, match mode (`m`),
macros, several files at once, pickers, LSP, per-language settings, the mouse.

Commands: `:w [FILE]`, `:q`, `:wq`, `:o FILE`, `:LINE`, `:recover`, and any plugin's. `!` forces.

Unsaved work is kept in `.NAME.goblin-recovery` beside the file, a second after you stop typing.

## Plugins

A plugin is a Roc app that lists its `commands` and has a `run` function from some text to a list of actions. An
`OnSelections` command gets the text of each selection (see `plugins/tidy.roc`), an `OnLines` command every line the
selections touch (see `plugins/comment.roc`, which is `Ctrl-c` and `Space c`). `roc test plugins/comment.roc` runs a
plugin's own tests.

`plugins/build.sh` compiles the Roc to native code and links it with a small host written in Blood (`plugins/host`) into
a program, which goblin starts afresh for each command. One that crashes, takes over two seconds or wants over 512 MB is stopped, and the text
is left alone. Rebuild one and the next command uses the new version.

Roc can only do what its platform offers, so a plugin built from source can't touch files or the network. One that
somebody else has built is an ordinary program that can, until goblin confines them (with Landlock and Seatbelt, say).

## Syntax colours

A plugin can colour languages that goblin doesn't know: `plugins/roc-syntax.roc` does it for Roc. Such a
plugin lists file `extensions` and has a `highlight` function from one line to spans of it, on the platform
`plugins/platform/highlighter.roc`. It only ever sees the lines on screen, one at a time, so it can't follow strings or
comments that go on over several lines. One that fails or takes over half a second is switched off until it's rebuilt.

Built in are:

Blood, C, Go, JSON and JavaScript, using Blood's `tree_sitter` package. `vendor/tree_sitter` is a copy of it
with one thing added: the scanner that Blood's own grammar needs (`scanner_blood.blood`). `tools/grammars/build.py` turns a grammar's
generated C into a table in `runtime/grammars`. Grammars that need their own scanner, such as Rust and Python, need
that scanner written in Blood first. The package stops at the first syntax error, so `src/syntax.blood` parses
in pieces, starting again after each one.

`tools/grammars/build.py blood` gets Blood's grammar and highlight query from the Blood commit in `grammars.txt`. Its
repository leaves out the generated parser, so this needs `tree-sitter` 0.25.3, the version Blood's own CI uses.

## Tests

`./blood test`. `src/helix_tests.blood` is made by `tools/helix_tests.py` from Helix's source; cases for missing
features are marked `@skip`.

## Licence

MPL-2.0, because much of the editing code is ported from Helix. `vendor/tree_sitter` and the grammars are MIT.
