# goblin

A modal terminal editor with [Helix](https://helix-editor.com)'s keys, written in
[Blood](https://github.com/anomalyco/blood), with plugins in [Roc](https://roc-lang.org).

![goblin with a Roc file open and a few lines selected](docs/screenshot.svg)

It's young. It edits files well and is careful with them, but it only opens one at a time, and it has only been
used on Linux (x86-64). On macOS and on ARM Linux its tests pass, but nobody has tried it yet.

## Getting started

The [releases](https://github.com/ddombrow/goblin/releases), once there are any, need nothing else. To build it you need
`clang`, `curl`, `make` (on Linux) and [Roc 0.1.0](https://github.com/roc-lang/roc/releases/tag/0.1.0) (`roc` on your
`PATH`; `tools/get-roc.sh` downloads it into `.tools/roc`).

```sh
tools/get-blood.sh      # downloads the Blood compiler into .tools (140 MB), once
./build.sh              # builds the editor and the plugins
./goblin FILE
```

`./build.sh test` also runs all the tests, and `./build.sh install` links goblin into `~/.local/bin` and its plugins
into `~/.config/goblin/plugins`. Without Roc you get the editor and no plugins.

If you don't know Helix: `i` to type, `Esc` to stop, `x` to select a line, `d` to delete, `u` to undo, `:w` to save
and `:q` to quit.

## What works

Selections, motions, jumps, editing, search, match mode, macros, registers, undo and insert mode follow Helix, and are
checked against Helix's own integration tests. `src/keymap.blood` lists every key. Not there yet: several files at once,
pickers, LSP, per-language settings, the mouse. The plan is in [docs/roadmap.md](docs/roadmap.md).

Commands: `:w [FILE]`, `:q`, `:wq`, `:o FILE`, `:LINE`, `:theme`, `:recover`, and any plugin's. `!` forces.

Unsaved work is kept in `.NAME.goblin-recovery` beside the file, a second after you stop typing.

## The clipboard

`Space y` copies to the system clipboard and `Space p` pastes from it (`Space Y`, `Space P` and `Space R` as in Helix). It
is also the register `+`, so `"+d` cuts. What does the work is `pbcopy`, `wl-copy`, `xclip`, `xsel` or `tmux`, whichever
is there. Without any, as over SSH, goblin asks the terminal to copy, which many can do; what other programs have copied
can then only be pasted with the terminal's own key.
Inside rex it does both, as the screen may be on another machine.

## Plugins

There are two kinds. One in Heme is a text file: save it as `NAME.heme` in `~/.config/goblin/plugins`, and its commands are
there. One in Roc is compiled, which takes longer to make, but it's faster on big files and can also colour a language.

### In Heme

Heme is a small typed language without side effects. This gives you `:shout`, which puts the selections in capitals:

```fsharp
let shout (c: Context) = [Replace (List.map (fun t -> Str.to_upper t.text) c.texts)]

let commands = [{ name = "shout", doc = "Put the selections in capitals", gets = Selections, run = shout }]
```

What a command is told and can ask for is in `runtime/heme/editor.heme`, and `plugins/comment.heme` is a longer example.
goblin reads the file again when it has changed. If something in it is wrong, its commands are gone, and using one says what
and in which line.

These plugins run in one more goblin (`goblin --host-plugins` in a list of processes), which starts with the first command
and is confined as below, but can't start programs at all. If it crashes, or takes over two seconds, you lose that one
answer and goblin starts another. You can type while a plugin is busy, but if you change the text, its answer is dropped.

### In Roc

A plugin is a Roc app with a list of `commands`:

```roc
commands = [{ name: "shout", doc: "Put the selections in capitals", gets: Selections, run: shout }]

shout = |c| [Replace(c.texts.map(|t| t.text.with_ascii_uppercased()))]
```

`gets` is the text it needs: `Selections`, `Lines` for every line they touch, or `Everything`. `run` turns that, and what
else it's told (the count, the path, where the selections are), into a list of things to do, such as changing the text or
selecting some of it. `plugins/platform/Editor.roc` has all of it. If a plugin asks for something that can't be done,
none of it is. `roc test plugins/tidy.roc` runs a plugin's own tests.

These come with goblin:

| Plugin | What it does |
| --- | --- |
| `comment.roc` | `Ctrl-c` and `Space c` turn line comments on and off |
| `increment.roc` | `Ctrl-a` and `Ctrl-x` add to and subtract from numbers and dates, also `:increment 5` |
| `reflow.roc` | `:reflow 100` breaks lines again to fit 100 columns |
| `tidy.roc` | `:sort`, `:shout`, `:surround` and `:trim`, mostly as examples |
| `roc-syntax.roc` | Colours and syntax for Roc files |

A plugin is a program: the Roc, compiled to native code, and a small host written in Blood (`plugins/host`), which
`./build.sh` builds first. After that Roc is all it takes to make one:

```sh
plugins/build.sh comment.roc                                          # into plugins/build
roc build plugins/comment.roc --output=plugins/build/comment.plugin   # does the same, without checking the platform
```

Or open its source in goblin and type `:plugin-build`. If Roc finds something wrong, the cursor goes there. Otherwise goblin
builds the plugin while you go on typing, which takes a few seconds, and says when it's done. It goes to
`~/.config/goblin/plugins`, or for goblin's own to `plugins/build`. This also works for one of yours that uses a platform from
a release, and needs no more than Roc. One that goblin couldn't use never replaces one that works.

The next command uses the new version. On Linux a plugin has all it needs in it, so it runs on any distribution. For this
`./build.sh` fetches and builds [musl](https://musl.libc.org) the first time, into `.tools`. goblin starts the program
afresh for each command. One that crashes, takes over two seconds or (on Linux) wants over 512 MB is stopped, and the text
is left alone.

### Both

If two plugins have the same command, yours gets it, else the first by file name, and goblin says so when you use it.

Plugins are the `.heme` and `.plugin` files in `~/.config/goblin/plugins`, and then those that came with goblin, in `plugins/build`
beside the program. One of yours with the same name replaces goblin's, and `NAME.heme` goes before `NAME.plugin`. If `$GOBLIN_PLUGINS` is set, it's only the ones
in there.

**A plugin can only read what goblin sends it and answer.** goblin confines each one before it starts, so it doesn't matter
who built it. It can't open your files, use the network, start programs, or see your environment variables. On Linux
seccomp and Landlock do this, which takes Linux 5.13 or later, and on macOS `sandbox-exec`. Where that doesn't work,
plugins don't run, and goblin says why. `src/confine.blood` has the rules.

A plugin can still change the file you use it on, as that's what most are for, so look at what one did before you save.
`plugins/build.sh` also refuses plugins that aren't on one of the platforms in `plugins/platform`, or in a release. Each
release has those as packages, so a plugin can be built from anywhere without goblin's source: its notes say how.

## Settings

They're in `~/.config/goblin/config.toml`. `:config-open` opens it and `:config-reload` reads it again. If something in it
is wrong, goblin says what and uses the rest. goblin never reads settings from a project's folder.

```toml
theme = "forest"
continue-comments = true                            # Enter, `o` and `O` in a comment start another

[keys.normal]
C-s = ":w"                                          # what you'd type after `:`, plugins' commands too
D = ["extend_line_below", "delete_selection"]       # several things, undone at once
H = "@xd"                                           # other keys to press
X = "no_op"                                         # nothing

[keys.normal.space]                                 # more keys after Space
s = ":sort"

[keys.insert]
j = { k = "normal_mode" }                           # jk to stop typing

[language.python]
indent = 4                                          # or "tab"
tab-width = 8
files = ["SConstruct"]                              # besides those goblin knows
comment-tokens = ["#", "#:"]                        # the first is what `Ctrl-c` puts in

[language.python.keys.normal]                       # only in Python
"=" = ":trim"
```

In a list, a command that needs something typed, such as `find_next_char` or `search`, gets it before the next one runs.
Esc drops the rest.

Keys and commands have the same names as in [Helix's config](https://docs.helix-editor.com/remapping.html), so `keys` can be
copied from there. goblin names the commands it doesn't have. `command_named` in `src/keymap.blood` lists the ones it does.

goblin tells a file's language by its name, or `:lang python` sets it. `indent` is for files that aren't indented yet: in
others goblin goes by what's there. `block-comment-tokens = { start = "/*", end = "*/" }` is for languages without
comments to the end of the line.

## Themes

`:theme forest` is the dark green one, and `:theme terminal` uses your terminal's own 16 colours, which is also what you
get if it has no more than those. goblin remembers which, in its settings.

## Syntax colours

Blood, C, Go, JSON and JavaScript are built in, using Blood's `tree_sitter` package. `vendor/tree_sitter` is a copy of
it with two things added: the scanner that Blood's own grammar needs (`scanner_blood.blood`), and how far the parser
looked ahead (`last_seen`). `tools/grammars/build.py`
turns a grammar's generated C into a table in `runtime/grammars`. Grammars that need their own scanner, such as Rust's
and Python's, need that scanner written in Blood first. The package stops at the first syntax error, so
`src/syntax.blood` parses in pieces, starting again after each one, and after a change only the pieces it could have
affected.

Plugins can colour other languages. Such a plugin lists file `extensions` and has a `highlight` function from one line
to spans of it, on the platform `plugins/platform/highlighter.roc`. It only sees the lines on screen, one at a time, so
it can't follow strings or comments that go on over several lines. One that fails or takes over half a second is
switched off until it's rebuilt.

On the platform `plugins/platform/language.roc` a plugin also has a function `parts`, for the keys that go by syntax:
`A-o` and the like, `mif` and `]f` for functions, and `mm` and `mi(`, which leave out brackets in strings and comments. It
gets the whole file and returns what's in it, in any order: from which byte up to which, and what that `is`.
`plugins/platform/Syntax.roc` lists what it can be. goblin works out what is in what. It's only asked when one of those
keys is pressed, and then has two seconds. `plugins/roc-syntax.roc` does both for Roc.

What a function, an argument or a string is in the built-in languages is in `runtime/grammars/NAME.objects.scm`: Helix's
queries, followed by goblin's own from `tools/grammars`. After changing those, run `tools/grammars/build.py --objects`.

`tools/grammars/build.py blood` gets Blood's grammar and highlight query from the Blood commit in `grammars.txt`. Its
repository leaves out the generated parser, so this needs `tree-sitter` 0.25.3, the version Blood's own CI uses.

## Tests

`./build.sh test` runs them all, as GitHub does for pull requests and `main`, on Linux and macOS;
`./blood test` runs the editor's.
`src/helix_tests.blood` is made by `tools/helix_tests.py` from Helix's source; cases for missing
features are marked `@skip`.

`tools/bench.py` times goblin in a terminal, beside Helix if that's installed, and fails if something has become far
slower or bigger than it was. Run it before and after changing how editing, colours or drawing work. It needs Python.

## Releases

Pushing a tag such as `v0.1.0` makes a draft release on GitHub, if all the tests pass on every system and each download works
once it's unpacked (`.github/workflows/release.yml`). The version is in `src/main.blood` and `package.blood`.
`tools/release.sh` makes the download for your own system in `dist`. On Linux goblin is linked with musl there, so that
it runs on any distribution, which makes it a little slower than one you build yourself.

## Licence

[MPL-2.0](LICENSE), as much of the editing code, its tests and most of the highlight queries are ported or taken from
[Helix](https://github.com/helix-editor/helix). `vendor/tree_sitter`, the grammar tables and Blood's highlight query are
MIT, with their licences beside them.
