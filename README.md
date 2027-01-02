# goblin

A modal terminal editor with [Helix](https://helix-editor.com)'s keys, written in
[Blood](https://github.com/anomalyco/blood), with plugins in [Goblish](https://github.com/ddombrow/goblish) and
[Roc](https://roc-lang.org).

![goblin with a Roc file open and a few lines selected](docs/screenshot.svg)

It's young. It edits files well and is careful with them, but it has only been used on Linux (x86-64). On
macOS and on ARM Linux its tests pass, but nobody has tried it yet.

## Getting started

The [releases](https://github.com/ddombrow/goblin/releases), once there are any, need nothing else. To build it you need
`clang`, `curl`, `make` (on Linux) and [Roc 0.1.0](https://github.com/roc-lang/roc/releases/tag/0.1.0) (`roc` on your
`PATH`; `tools/get-roc.sh` downloads it into `.tools/roc`). On ARM, Blood needs Clang 18 or newer, or Apple's
Clang 17.

```sh
tools/get-blood.sh      # downloads the Blood compiler into .tools (140 MB), once
./build.sh              # builds the editor and the plugins
./goblin FILE
```

`./build.sh test` also runs all the tests, and `./build.sh install` links goblin into `~/.local/bin`.
Roc is only for extensions of your own in it: without it you get all of goblin, and can write plugins.

If you don't know Helix: `i` to type, `Esc` to stop, `x` to select a line, `d` to delete, `u` to undo, `:w` to save
and `:q` to quit.

## What works

Selections, motions, jumps, editing, search, match mode, macros, registers, undo and insert mode follow Helix, and are
checked against Helix's own integration tests. `space ?` lists every command and its keys. The mouse isn't there
yet. The plan is in [docs/roadmap.md](docs/roadmap.md).

A new line goes in by a level after an open bracket, and after what else starts a block in a language, such as `:` in Python or
`if (x)` in C. `Enter` between two brackets gives them a line each, and a closing one typed first on a line moves back to where
its block starts. goblin goes by the lines above for this, where Helix goes by the syntax tree, so it also works in languages
without colours, and it never lines anything up with a bracket.

An opening bracket or quote brings its closing one. Typing that goes over it, a space between two brackets becomes two, and
Backspace right after the first takes both. Which ones there are depends on the language, as in Helix: Rust has no `'`, and HTML has
`<`. Unlike in Helix, the third quote of a `"""` doesn't bring a fourth, one after a backslash stays by itself, and
a language's `auto-pairs` in the settings also counts where they're off for the others.

While a key such as `space`, `g` or `mi` waits for another, a box shows what can follow, with your own keys too.

`gf` opens the file whose name is at the cursor, or each one that's selected, and goes to the line in `main.c:12:5`. It looks beside
the open file, and then where goblin runs. Unlike in Helix, a name without a file doesn't start a new one.

`gw` puts two letters on each word on the screen, and typing them goes there, or extends the selection to it in select mode.
`space j` lists the places you jumped from, the latest first.

Commands: `:w [FILE]`, `:q`, `:wq`, `:o FILE`, `:LINE`, `:theme`, `:recover`, and any plugin's. `!` forces.

`:update` saves only what has changed, and `:move FILE` gives the file another name on the disk too; `:move!` also makes the
folder or replaces what's there. A language server isn't asked to change what refers to the file. `:reload` reads the file
again and `:reload-all` all that are open, which `u` takes back. `:earlier` and `:later` go through everything the text
ever was, by so many changes or by time, as in `:earlier 10m` or `:later 1h 30m`.

`:wbc` saves the file and closes it. `:read FILE` puts a file's text in at the cursor, `:line-ending crlf` changes what all lines end
with, as one change, and `:indent-style 2` or `:indent-style t` what a level of indent is from there on.

As in Helix there are commands without a key of their own, which you can give one in the settings: moving by the parts of
`subWord` and `sub_word` (`move_next_sub_word_start` and the like), and yanking all selections as one text (`yank_joined`, or
`:yank-join ,` for what goes between them).

`|` runs a shell command for each selection and puts what it says in its place, such as `|sort` or `|jq .`. `!` puts what a command
says before each selection and `Alt-!` after it, `$` keeps the selections for which a command succeeds, and `Alt-|` only gives
them to it. If it fails for one of them nothing changes, and you see why. While it runs, other keys wait and `Ctrl-c` stops it.
`:sh make`, or `:!make`, shows what a command says in a box once it's done (the start and the end if it's a lot), and you can go on typing meanwhile. `:sh` shows
that again, and `:sh-stop` stops it, as quitting does. A warning shows at the bottom, where Helix puts it in your text. These can
be bound to keys too, as in `F5 = ":sh make"`. Plugins can't run them, and nothing in a project's folder can.

`:cd FOLDER` goes to another folder, `:cd` to your own, `:cd -` back to the last one, and `:pwd` says which it is.
`Ctrl-z` goes back to the shell, where `fg` brings goblin back.

`:set auto-format true` changes a setting until you quit, `:toggle auto-pairs` turns one on or off, and `:get theme` says
what it is. Those for keys and languages are only in the settings file.

`:o` keeps the other files open, and `goblin A B` opens several. `gn` and `gp` go to the next and the one before, `ga` to
the last one you were in, and `gm` to the last one you changed. `:bc` closes a file, `:bco` the others and `:bca` all, and
`:new` starts an empty one. `:wa` saves all and `:wqa` quits after that. `Ctrl-o` and `Ctrl-i` go back and forth between
files too. With several open, the bottom line says which of them you're in, such as `2/3`. `:o!` reads the file again, and
what wasn't saved in it is lost.

`space f` lists the files in the project, which is the nearest folder up with a `.git` in it, and `space F` those in the
folder that goblin runs in. `:o FOLDER` and `goblin FOLDER` list another. Hidden files and what git ignores are left out.
Type some letters of the name, go up and down with the arrows or `Ctrl-p` and `Ctrl-n`, and open the file with `Enter`.
`Alt-Enter` opens it and keeps the list, and `Ctrl-t` hides what's shown beside it. `^src`, `.md$`, `'word` and `!test` ask
for the start, the end, those letters in a row, and what's not to be in the name. `space b` lists the open files, `+`
being the ones with unsaved changes, and `space '` brings back the last list.

`space e` lists what's in the project's folder itself, and `space .` what's in the folder of the file you're in. Folders come first,
and `Enter` goes into one, or up with `../`, which brings you to the one you came from. Folders with only another folder in them
are passed at once. Hidden and ignored files are there too, and archives, which Helix leaves out.

`space /` searches the text of all files in the folder that goblin runs in, as you type. It takes a pattern, as `/`
does, and lists each line that has it, also where that isn't saved yet. `Enter` goes to the line and `n` to the next
match there. With nothing typed, `Enter` searches for the last pattern again. `TODO %p src` only looks in files with
`src` in their names. Files over 10 MB are left out, and it says how many those were.

`space ?` lists every command, plugins' included, with its keys, yours if you've changed them, and what it does. Type part
of the name or words from the description, and `Enter` runs it. The names are those for keys in the settings.

Unsaved work is kept in `.NAME.goblin-recovery` beside the file, a second after you stop typing or when you go to
another file.

## Language servers

goblin starts the usual language server for a file's language if it's on your `PATH`, such as `gopls`, `rust-analyzer`, `clangd`
or `typescript-language-server`. Where there are several, such as for Python, it's the first one in
[the list](src/servers.blood) that's there. `~/.config/goblin/config.toml` can name another, or none:

```toml
[language.python]
server = ["pylsp", "-v"]

[language.markdown]
server = []
```

`lsp = { enable = false }` is for none at all. Some servers run what's in a project, as `rust-analyzer` does with build scripts,
so that's for when you open code you don't trust.

Lines with a problem get a `●`, and the bottom line says what it is when you're there. `]d` and `[d` go to the next one
and the one before, and `]D` and `[D` to the last and the first. `space h` selects the name you're on wherever this file has
it, `gd` goes to where something is defined, and `space k` says what it is, in a box that `Ctrl-d` and
`Ctrl-u` scroll and any other key closes. There's one server for each project, which is the folder with its `go.work` or
`go.mod`, its `Cargo.lock` or `Cargo.toml`, or else its `.git`, and it knows what isn't saved in all your open files.
It's stopped when you close the last of them. `:lsp-restart` starts it again, and `:lsp-stop` stops it.

`gr` lists where something is used, in the whole project: type part of a file name or of the line to narrow it, and
`Enter` goes there. `space '` brings the list back. `gi` goes to what implements something, `gy` to the definition of its
type and `gD` to its declaration, for servers that know. Where there are several, they're listed too, also for `gd`.

While you type, a list of what can come next opens after a short pause, or at once after a `.` and the like, and
`Ctrl-x` asks for it. `Tab` and `Shift-Tab` go through it and put each entry into the text to look at. Typing on or
`Enter` keeps it, and `Ctrl-c` takes it out again. If it needs an import, that's added too. `auto-completion = false` in
the settings leaves only `Ctrl-x`.

Some entries come with places to fill in, such as what a function takes. The first is selected, and what you type replaces what's
suggested there. `Tab` goes to the next and `Shift-Tab` back, and after the last one, or once you leave insert mode, `Tab` is a
tab again. `lsp = { snippets = false }` turns these off for servers started after that.

Without a server there's completion too, and with one these are in the same list. After a `/`, the names in that folder are
offered, which is looked for from the file's own folder, or from `/` or `~/`. After seven letters, or with `Ctrl-x` after any,
it's the words in your open files that start with the same letter, the nearest first. The settings `path-completion` and
`word-completion` change that.

While you type a function's arguments, what it takes is shown above the line, with the one you're at marked. `Alt-n` and `Alt-p`
go through the ways to call it if there are several. `auto-signature-help = false` turns that off, and then the command
`signature_help` still shows it if you give it a key.

`space r` renames what the cursor is on, wherever it's used. Files that weren't open are opened for it, and nothing is saved
until you say so, with `:wa`. Undoing is for each file by itself. If some of it can't be done, nothing is.

`space a` lists what the server offers to do about the code at the cursor or what's selected, such as mending a mistake or
taking out a function. The one you choose is done like a renaming: all of it or nothing, in any files, and not saved.

`space s` lists the names defined in the file, and `space S` those in the whole project, which the server looks for as you
type. Without a server, or until it's ready, `space s` goes by the file's syntax, in all the built-in languages: headings in
Markdown, and the keys at the top in JSON and YAML. `syntax_symbol_picker` always does that, if you give it a key. `space d` lists what's wrong in the file and `space D` in the project, errors first. How much of the project that is
depends on the server.

`:format` formats the file and `=` what's selected, which fewer servers can do: `gopls`, `rust-analyzer` and
`goblish lsp` only format whole files. It's one step to undo, and the cursor stays where it was. With `auto-format = true`
in the settings, files are formatted when you save them. Unlike in Helix, that's off for every language until you say so.
If that takes over two seconds, or the code has a mistake in it, the file is saved as it is and goblin says why.

The protocol is in an extension (`extensions/blood/lsp`), which is confined like the others: goblin starts the server and
passes on what they say to each other. The server itself isn't confined, and may do whatever you may.

## The clipboard

`Space y` copies to the system clipboard and `Space p` pastes from it (`Space Y`, `Space P` and `Space R` as in Helix). It
is also the register `+`, so `"+d` cuts. What does the work is `pbcopy`, `wl-copy`, `xclip`, `xsel` or `tmux`, whichever
is there. The text last selected with the mouse on Linux is the register `*`, with commands such as `paste_primary_clipboard_after`
and `:primary-clipboard-yank`. Without any, as over SSH, goblin asks the terminal to copy, which many can do; what other programs have copied
can then only be pasted with the terminal's own key.
Inside rex it does both, as the screen may be on another machine.

## Plugins

A **plugin** is a text file in Goblish or Roc: save it as `NAME.goblish` or `NAME.roc` in `~/.config/goblin/plugins`, and its
commands are there. An **extension** can do the same, but is a program, written in Roc or Blood and compiled. That takes longer
to make, and pays off where there's much to work out: saying what a file of 400 KB consists of takes 0.04 seconds instead of 0.4.

These come with goblin:

| Plugin | What it does |
| --- | --- |
| `comment.goblish` | `Ctrl-c` and `Space c` turn line comments on and off |
| `increment.goblish` | `Ctrl-a` and `Ctrl-x` add to and subtract from numbers and dates, also `:increment 5` |
| `reflow.goblish` | `:reflow 100` breaks lines again to fit 100 columns |
| `calc.roc` | `:calc` works out the sums in a file: [see below](#a-calculator) |
| `tidy.goblish` | `:sort`, `:shout`, `:surround` and `:trim`, mostly as examples |
| `roc-syntax.goblish` | Colours and syntax for Roc files |

### Plugins, in Goblish

Goblish is a small typed language without side effects. This gives you `:shout`, which puts the selections in capitals:

```fsharp
let shout (c: Context) = [Replace (List.map (fun t -> Str.to_upper t.text) c.texts)]

let plugin = [Command { name = "shout", doc = "Put the selections in capitals", gets = Selections, run = shout }]
```

What a command is told and can ask for is in `runtime/goblish/editor.goblish`, and `plugins/tidy.goblish` has more examples.
To see what's wrong while you write one, and what can come next, have `goblish` on your `PATH`: goblin uses it as a
[language server](#language-servers). It knows goblin's own modules from `goblish.api`, which goblin writes next to your
plugin when you open or save it. `goblish check` uses that file too. `goblish lsp` takes Goblish 0.7.0.

goblin reads the file again when it has changed. If something in it is wrong, its commands are gone, and using one says what
and in which line.

A plugin can have several files: `import MyWords` at the top is for `my_words.goblish` next to it, and then
`MyWords.twice` is what that calls `twice`. Two plugins can import the same one. A file that's only there for others
needs no `plugin` of its own.

### Plugins, in Roc

The same in Roc, which needs nothing installed either, as [Pinfeather](https://github.com/ddombrow/pinfeather) in goblin runs it:

```roc
app [commands] { pf: platform "platform/main.roc" }

import pf.Editor

commands : List(Editor.Command)
commands = [{ name: "shout", doc: "Put the selections in capitals", gets: Selections, run: shout }]

shout : Editor.Context -> List(Editor.Action)
shout = |c| [Replace(c.texts.map(|t| t.text.with_ascii_uppercased()))]
```

`runtime/roc/Editor.roc` has what a command is told and can ask for, and the files in `extensions` work as plugins too. goblin
has the platform itself, so the one in the first line doesn't have to be there. If you have Roc, a link to
`runtime/roc` named `platform` beside your plugin lets `roc check`, `roc test` and your editor find it. `import Words` is for
`Words.roc` next to it. Packages, other folders and files that aren't Roc can't be imported. Pinfeather has nearly all of Roc
0.1.0, and says so if you use something it lacks. Loading one takes some milliseconds more than in Goblish, and running it
about as long.

#### A calculator

`plugins/calc.roc` is a bigger example: a tokenizer, a parser and a type for sums, with its own tests, in one file. `:calc` puts
the answer after each `=>`, in any file. Change a number and run it again, and the old answers are replaced:

```
- rent = 1_250
- food = 412.35
- total = sum => 1662.35

total + 20% => 1994.82
round(total / 3, 2) => 554.12
```

A line can give what it works out a name for the lines after it, and can be in a line comment or a list. `sum` is
everything named since the last empty line or the last `sum`, unless you name something `sum` yourself. There's
`+ - * / ^`, brackets, percentages and `round`. Numbers are Roc's `Dec`, so `0.1 + 0.2` is exactly `0.3`, and they have 18
decimal places. `:calc total * 12` only says the answer at the bottom of the screen. If a sum has a mistake, its line
stays as it is, and goblin says which one it is.

### Plugins that do something by themselves

A plugin can also have listeners, which goblin runs when something happens. This one, in Goblish, says how many lines are too long:

```fsharp
let long (c: Context) =
    let n = c.texts |> List.flat_map (fun t -> Str.split "\n" t.text) |> List.filter (fun line -> Str.len line > 100) |> List.len
    [Show (if n = 0 then "" else $"{n} long")]

let plugin = [Listener { on = [Opened, Paused], gets = Everything, run = long }]
```

In Roc it's a list named `listeners`, beside `commands`, on the platform `listener.roc`, as in `examples/todo.roc`, which marks each
TODO. `examples/tidy_on_save.goblish` changes what's saved. goblin doesn't run these two unless you put them in your folder.

| Event | When |
| --- | --- |
| `Opened`, `Closed`, `Left` | A file is there for the first time or gone, or you went to another |
| `Paused`, `Typed` | The text has changed, or something was typed in insert mode: `arg` is what |
| `Moved` | Something else is selected or on the screen |
| `ModeChanged`, `Ran` | `arg` is the mode before, or the names of the commands that ran |
| `Saving`, `Saved` | Before `:w` and the like write a file, and after any saving |
| `ProblemsChanged`, `ServerStarted`, `ServerStopped` | From a language server: `arg` is its name |
| `BranchChanged`, `ChangesChanged` | git has another branch, which was `arg`, or other lines differ from the last commit |
| `SettingsChanged`, `FocusGained`, `FocusLost` | `:set` or `:config-reload`, and going to another window and back |

These are all of [Helix's](https://github.com/helix-editor/helix/blob/master/helix-view/src/events.rs), and some more.
Besides a message, a listener can ask for `Notes` about places in the text, which are shown like problems and which `]d` goes to,
for `Show`, a few words in the status line, and for `Remember`, which is then in `c.memory`. Commands can ask for these too. Both
are also told the branch, the changed lines and the problems.

- **None runs while you type,** but only once you've pressed no key for 0.2 seconds. What has happened several times by then is told once.
- **Only `Saving` can change the text,** and `u` takes that back. It has a second, and your file is saved whatever it does. With
  `auto-save` it isn't asked.
- **One that fails or takes over two seconds is switched off** until its file changes, and goblin says so.
- What's remembered is gone when goblin ends.

### How plugins run

Plugins run in one more goblin (`goblin --host-plugins` in a list of processes), which starts when
something needs a plugin: just after the text is on screen in a file goblin has no grammar for, else with the first command.
It's confined as below, and on Linux can't even start itself again. If it crashes, or a command takes over five seconds,
you lose that one answer and goblin starts another. Listeners have a process like this of their own. You can type while a plugin is busy, but if you change the text, its
answer is dropped.

### Extensions

An extension in Roc is an app with a list of `commands`, just as a plugin in Roc is:

```roc
commands = [{ name: "shout", doc: "Put the selections in capitals", gets: Selections, run: shout }]

shout = |c| [Replace(c.texts.map(|t| t.text.with_ascii_uppercased()))]
```

`gets` is the text it needs: `Selections`, `Lines` for every line they touch, or `Everything`. `run` turns that, and
what else it's told (the count, the path, where the selections are), into a list of things to do, such as changing the
text or selecting some of it. `extensions/platform/Editor.roc` has all of it. If an extension asks for something that
can't be done, none of it is. `roc test extensions/tidy.roc` runs an extension's own tests.

An extension is a program: the Roc, compiled to native code, and a small host written in Blood (`extensions/host`), which
`./build.sh` builds first. After that Roc is all it takes to make one:

```sh
extensions/build.sh comment.roc                                                # into extensions/build
roc build extensions/comment.roc --output=extensions/build/comment.extension   # does the same, without checking the platform
```

Or open its source in goblin and type `:extension-build`, anywhere but in a folder for plugins, where it is one already.
If Roc finds something wrong, the cursor goes there. Otherwise goblin builds the extension while you go on typing, which
takes a few seconds, and says when it's done. It goes to `~/.config/goblin/extensions`, or for goblin's own to
`extensions/build`. This also works for one of yours that uses a platform from a release, and needs no more than Roc.
One that goblin couldn't use never replaces one that works.

The next command uses the new version. On Linux an extension has all it needs in it, so it runs on any distribution. For
this `./build.sh` fetches and builds [musl](https://musl.libc.org) the first time, into `.tools`. goblin starts the
program afresh for each command. One that crashes, takes over two seconds or (on Linux) wants over 512 MB is stopped,
and the text is left alone.

`extensions` has goblin's own plugins in Roc as well, as examples. goblin uses those in Goblish instead, unless you put one
of these in your folder. For one in Blood, `extensions/blood/probe` is the smallest example, and `extensions/blood/lsp` a large one
that keeps running.

### Both

Here extensions count as plugins. If two have the same command, yours gets it, else the first by file name, and goblin
says so when you use it.

goblin looks in `~/.config/goblin/plugins` and `~/.config/goblin/extensions`, and then in `plugins` and
`extensions/build` beside the program for those that came with it. Plugins are only looked for in `plugins`, as a `.roc` file
anywhere else is the source of an extension. One of yours with the same name replaces goblin's, and in the same place
`NAME.goblish` goes before `NAME.roc`, and that before `NAME.extension`. If `$GOBLIN_PLUGINS` is set, it's only the ones in
there.

**A plugin can only read what goblin sends it and answer.** goblin confines each one before it starts, so it doesn't matter
who built it. It can't open your files, use the network, start programs, or see your environment variables. On Linux
seccomp and Landlock do this, which takes Linux 5.13 or later, and on macOS `sandbox-exec`. Where that doesn't work,
plugins don't run, and goblin says why. `src/confine.blood` has the rules.

A plugin can still change the file you use it on, as that's what most are for, so look at what one did before you save.
`extensions/build.sh` also refuses extensions that aren't on one of the platforms in `extensions/platform`, or in a
release. Each release has those as packages, so a plugin can be built from anywhere without goblin's source: its notes
say how.

## Changes since the last commit

In a git repository there are marks beside the lines that are new, others than before, or where some were taken out. `]g` and
`[g` go to the next change and the one before, and `]G` and `[G` to the last and the first. `:reset-diff-change`, or `:diffg`,
puts the changes that are selected back to what was last committed. `mig` selects the change the cursor is in.

`space g` lists the files that have changed, staged or not, and those that git doesn't know yet, with what has become of each.

All this needs `git` to be installed. No program that a repository's own settings name for its files is run for it, so with
some of those, files that haven't changed may be listed too.

## Settings

They're in `~/.config/goblin/config.toml`. `:config-open` opens it and `:config-reload` reads it again. If something in it
is wrong, goblin says what and uses the rest. From a project's folder it only reads `.editorconfig`, which is about indentation
and saving.

```toml
theme = "forest"
auto-pairs = true                                   # typing `(` brings its `)`; or only { "(" = ")" }
continue-comments = true                            # Enter, `o` and `O` in a comment start another
auto-completion = true                              # offer completions while you type
path-completion = true                              # names of files among them
word-completion = { enable = true, trigger-length = 7 }   # and words, after so many letters
auto-info = true                                    # show what can follow a key such as `space` or `g`
lsp = { enable = true, snippets = true }            # start language servers, and let them offer places to fill in
auto-signature-help = true                          # show what a function takes while you type its arguments
display-signature-help-docs = true                  # and what's said about it
line-number = "absolute"                            # or "relative": counted from the line you're on, but for when you type
scrolloff = 5                                       # lines and columns to keep on screen around the cursor
rulers = []                                         # columns to mark, such as [80, 100]
insert-final-newline = true                         # when saving, end the last line
trim-trailing-whitespace = false                    # and take out blanks at the ends of lines
trim-final-newlines = false                         # and empty lines at the end
editor-config = true                                # do as a project's `.editorconfig` says
shell = ["sh", "-c"]                                # what runs the commands for `|` and the like
auto-format = false                                 # format files when they're saved, if the language server can
cursorline = false                                  # have the line you're on stand out
bufferline = "never"                                # list the open files at the top: "always", or "multiple" if there are several
search = { smart-case = true, wrap-around = true }  # case only counts if there's a capital, and go on at the other end
auto-save = { focus-lost = false, after-delay = { enable = false, timeout = 3000 } }   # when you leave the window, or after so many ms

[whitespace]
render = "none"                                     # or "all", or only some, as in { tab = "all", newline = "all" }
characters = { space = "·", nbsp = "⍽", nnbsp = "␣", tab = "→", tabpad = " ", newline = "⏎" }

[indent-guides]
render = false                                      # lines that show how far text goes in
character = "│"
skip-levels = 0                                     # leave out the first ones

[statusline]
left = ["mode", "file-name", "file-modification-indicator", "open-files"]
center = []
right = ["plugins", "selections", "position"]           # `plugins` is what they have to `Show`
separator = "│"
mode = { normal = "NOR", insert = "INS", select = "SEL" }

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
rulers = [88]                                       # only here
auto-format = true                                  # only here
files = ["SConstruct"]                              # besides those goblin knows
auto-pairs = false                                  # only here
comment-tokens = ["#", "#:"]                        # the first is what `Ctrl-c` puts in

[language.python.keys.normal]                       # only in Python
"=" = ":trim"
```

Besides those above, `statusline` can have `file-base-name`, `file-type`, `file-line-ending`, `file-indent-style`, `file-encoding`,
`total-line-numbers`, `diagnostics`, `primary-selection-length`, `position-percentage`, `version-control`, `register`, `separator`
and `spacer`. The keys you've typed and a macro being recorded are always shown.
Unlike in Helix, what comes after the end of the last line isn't counted as one.

`auto-save` saves all files that have changed and a name, without formatting them. It doesn't replace one that
something else has changed, and says so. After a delay it only saves once you've stopped typing and left insert mode.

In a list, a command that needs something typed, such as `find_next_char` or `search`, gets it before the next one runs.
Esc drops the rest.

Keys and commands have the same names as in [Helix's config](https://docs.helix-editor.com/remapping.html), so `keys` can be
copied from there. goblin names the commands it doesn't have. `command_named` in `src/keymap.blood` lists the ones it does.

goblin tells a file's language by its name, or `:lang python` sets it. `indent` is for files that aren't indented yet: in
others goblin goes by what's there. `block-comment-tokens = { start = "/*", end = "*/" }` is for languages without
comments to the end of the line.

Of `.editorconfig`, goblin takes `indent_style`, `indent_size`, `tab_width`, `end_of_line` for new files,
`trim_trailing_whitespace` and `insert_final_newline`. They count for more than the settings and what's in the file, as in Helix.
`:config-reload` reads the one for the file you're in again.

## Themes

`:theme forest` is the dark green one, and `:theme terminal` uses your terminal's own 16 colours, which is also what you
get if it has no more than those. goblin remembers which, in its settings.

## Syntax colours

Blood, C, Go, JSON, JavaScript, TypeScript (also with JSX), Python, Rust, Bash (also used for other shells), HTML, CSS, Markdown,
TOML, YAML and Goblish are built in, using Blood's `tree_sitter` package. `vendor/tree_sitter` is a copy of it with three
changes: the scanners that some of the grammars need (`scanner_*.blood`), how far the parser looked ahead (`last_seen`),
and queries that stay quick when a node has thousands of others in it (`named_known`). `tools/grammars/build.py` turns a grammar's generated C into a table in
`runtime/grammars`. If it has a `scanner.c` of its own, that has to be written in Blood first. The package stops at the
first syntax error, so `src/syntax.blood` parses in pieces, starting again after each one, and after a change only the
pieces it could have affected.

Text in another of these languages has the colours of that one: code in Markdown, and the YAML or TOML at its start, CSS
and JavaScript in HTML, what a macro in Rust or C consists of, and CSS, HTML or JSON in a JavaScript
template. That goes by Helix's `injections.scm` queries, and is in `src/nested.blood`. Code in Markdown can be called by a language's name or by an ending such as `rs`. Selecting by
syntax doesn't look into such text yet.

Plugins can colour other languages. In Goblish such a plugin has a `Language` in its list:

```fsharp
let highlight line = [{ len = Str.len line, tone = if Str.starts_with ";" line then Comment else Plain }]

let plugin = [Language { extensions = ["ini"], highlight = highlight, parts = None }]
```

`highlight` only sees the lines on screen, one at a time, so it can't know about a comment that started above. If it
fails or takes over half a second, there are no colours until the plugin changes. With `parts = Some f` it also has a
function for the keys that go by syntax, which says what the whole file consists of. That's only asked when one of those
keys is pressed, and then has two seconds. `runtime/goblish/syntax.goblish` lists what it can say, and
`plugins/roc-syntax.goblish` does both for Roc. In Roc the same goes by the platforms `highlighter.roc` and
`language.roc` in `extensions/platform`.

What a function, an argument or a string is in the built-in languages is in `runtime/grammars/NAME.objects.scm`: Helix's
queries, followed by goblin's own from `tools/grammars`. After changing those, run `tools/grammars/build.py --objects`.
The names that `space s` lists without a server are in `NAME.names.scm` there, which are goblin's own and are changed in place.

`tools/grammars/build.py blood` gets Blood's grammar and highlight query from the Blood commit in `grammars.txt`. Its
repository leaves out the generated parser, so this needs `tree-sitter` 0.25.3, the version Blood's own CI uses.

## Tests

`./build.sh test` runs them all, as GitHub does for pull requests and `main`, on Linux and macOS;
`./blood test` runs the editor's. `src/contract_tests.blood` has one set of cases for plugins and extensions in every language,
with a small one in each: `extensions/tests/probe.goblish` and the like.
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
MIT, with their licences beside them. So is [Goblish](https://github.com/ddombrow/goblish), which `package.blood` pins; its
licence is in `vendor/goblish`. [Pinfeather](https://github.com/ddombrow/pinfeather) is under the UPL, as Roc is, whose library
it has parts of: both licences are in `vendor/pinfeather`.
