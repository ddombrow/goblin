# Roadmap

The aim is **basic parity with Helix**: someone who uses Helix for everyday coding could switch to goblin for a day and
not have to go back. And **whatever isn't core to the editor should be a plugin** in Goblish, or an
extension in Roc where it needs the speed.

## What is core?

Something belongs in the Blood core only if at least one of these is true:

- **It's needed at every key or frame:** text, selections, motions, undo, drawing, syntax trees.
- **Other things are built on it:** search, registers, macros, several open files, the list you pick from.
- **It needs rights a plugin shouldn't have:** the terminal, files, starting programs, confining plugins.

Everything else is a plugin. Where a feature is part one and part the other, the core gets the smallest general piece
(a list to pick from) and a plugin the rest (which files are in it). If a plugin can't do something, the first question
is what the plugin API lacks, not how to add it to the core.

| Core (Blood) | Plugins (Goblish, Roc) and extensions (Roc, Blood) |
| --- | --- |
| Search, regex selection, match mode, macros, jumps | Comments, increment, sort, reflow (all done), case styles |
| Open files, and the picker's list and matching | What's in each picker: files, open files, text in files, symbols |
| Starting programs, when a plugin is allowed to | Formatters, shell pipes, Git changes, language servers |
| Tree-sitter, and drawing colours | Colours for other languages (Roc done), themes |
| Reading settings and keys | Commands to bind keys to, and what each language needs |

## Now: what's missed in a day's work

Agreed on 2027-01-01: first parity with Helix in what's used every day, in this order, and then look again at where to go.

- [x] **Indentation:** a new line goes in after a bracket, `:` in Python and the like, and comes back out
- [x] **Small things:**
      - [x] Automatic pairs, by language
      - [x] `gf`, which opens the file whose name the cursor is on
      - [x] What can follow a key such as `space` or `g`, shown while it's waited for
      - [x] The usual language server for each language, without naming it in the settings
      - [x] Keys: `gw`, `space j`, `space h`, `[D` and `]D`, `Ctrl-z`
      - [x] Commands: `:reload-all`, `:cd`, `:update`, `:move`, `:earlier`, `:later`, `:lsp-restart`, `:set`
      - [x] Settings: relative line numbers, the margin when scrolling, rulers, blanks at the ends of lines and the last line's
            end when saving, `.editorconfig`
- [x] **Shell commands:** `|` `!` `$` and `:sh`, for what you type yourself. Plugins that ask for a program are in step 4
- [x] **Snippets** in completion
- [x] **Shell, HTML and CSS** syntax

Looked at again on 2027-01-01, against Helix's own commands and settings. Next were:

- [x] **File explorer:** `space e` and `space .`
- [x] **Settings:** `cursorline`, `bufferline`, `search`, `statusline`, `auto-save`, `whitespace`, `indent-guides`
- [x] **Commands:** parts of words, `:wbc`, `:goto`, `:read`, `:line-ending`, `:indent-style`, joined yanks, the primary clipboard

What's left of what Helix has, not in an agreed order yet:

- [ ] The mouse
- [ ] Soft wrap, and splits. Both change how the screen is drawn, so they're planned together
- [ ] From language servers: inlay hints, and highlighting the other uses of a name
- [ ] More languages: SCSS, Java, C++, Lua, Ruby

The steps below are how goblin got here, with what's left of each.

## 1. Make plugins safe to grow

Small, and best done before there are more plugins.

- [x] `extensions/build.sh` refuses an extension whose platform isn't one of goblin's.
- [x] Say so when two plugins have the same command.
- [x] Tests on GitHub for pull requests and `main`, on Linux and macOS.
- [x] Tests for drawing.

## 2. Search and regex selection (core)

Uses Blood's `regex` package, which is already a dependency.

- [x] `/` `?` `n` `N`, showing matches while typing; `*` and `A-*`
- [x] `s` `S` to select and split by regex; `K` `A-K` to keep and drop selections
- [x] A benchmark of selecting every match in a large file, in `tools/bench.py`

## 3. The rest of the editing keys (core)

- [x] Match mode: `mm`, `mi` and `ma` for pairs, words and paragraphs, and `ms` `mr` `md`. It could be a plugin, but it
      has to combine with counts and macros, and Helix's tests for it run on the core.
- [x] `.` to repeat an insert, and macros (`Q` `q`)
- [x] Jumps: `C-o` `C-i` `C-s`; `gt` `gc` `gb`; `g.`
- [x] The system clipboard: `space y` `space p` and the rest
- [x] `zj` `zk`, sticky `Z`, and `A-u` `A-U`
- [x] Syntax tree selection: `A-o` `A-i` `A-n` `A-p` `A-a` `A-I` `A-b` `A-e`
- [x] More by syntax: functions and the like in `mi` and `ma`, going to them with `]` and `[`, and brackets that are in
      strings and comments not counting

## 4. A plugin API that can do real work

This decides how much can stay out of the core, so it comes before the features that need it. Plugins stay native
programs, as syntax needs the speed, and stay pure functions, with the editor doing everything that has an effect. People
who only use goblin should need neither Roc nor Blood.

- [x] **See more and do more:** where the selections are, the count, and the whole text for commands that ask; changes by
      place, and setting the selections. With increment (`C-a` `C-x`) and `:reflow`.
- [x] **Confinement:** seccomp and Landlock on Linux, and Seatbelt on macOS, as malachi does. goblin confines a plugin before it
      starts, so that it doesn't matter who built it. It's also what makes permissions mean something.
- [x] **No compilers needed:**
      - [x] Plugins on Linux need nothing from the system, so one build runs on any distribution, and they can't open
            any file.
      - [x] Building an extension with only Roc, with goblin's half built already.
      - [x] Releases with our plugins built in.
- [x] **Settings:** a file for the theme, key bindings (also to plugin commands, and by language), indentation and what a
      comment looks like by language, and `:extension-build` for the extension you're editing.
- [ ] **Ask for things:** a plugin asks for something (run this program, a line from the user), and is run again from the
      start with the answers so far. What it may ask for is declared, and approved when it's first used. Then shell
      pipes (`|` `!` `$`), and formatters for languages without a server that does it.
- [ ] **Plugins in Goblish,** a small typed language without side effects, made to be embedded. A plugin is then a text file:
      no Roc, no building, and well under 0.1 ms to run on a few lines. They run in a plugin host (`src/sidecar.blood`),
      which is goblin started once more and confined like extensions, and on Linux more tightly, as it can't start any program. It
      stays running, and if it crashes or hangs goblin starts another. This is instead of keeping each extension running.
      - [x] A prototype: the host, confined, with `comment` run in it and killed in the middle of a call
      - [x] Goblish in a repository of its own, with a version to depend on: `package.blood` pins it
      - [x] goblin uses the host: `.goblish` files in the plugins folder, read again when they change, and what's wrong in
            one shown with its line. Typing waits 50 ms for a plugin at most, and an answer for text that has changed is dropped.
      - [x] Try to break out of the host, as `extensions/check_confined.sh` does for the others, and fuzz Goblish: by hand, on Linux
      - [x] `comment`, `increment`, `reflow` and `tidy` in Goblish. The ones in Roc are only there to compare them with.
      - [x] Colours and syntax from Goblish, for Roc. (Goblish itself has a grammar now.) It says the same as the one in Roc
            did: in 0.6 ms rather than 1.0 for the colours of 50 lines, and 23 ms rather than 5 for what 1,175 lines consist of.
      - [x] Help while you write one: a grammar for Goblish, its language server, and `goblish.api` with what goblin adds
      - [x] Plugins of several files, with `import`
      - [x] Plugins in Roc are now **extensions,** for what needs the speed: language servers and heavy computing
- [ ] **Two paths, two languages on each.** Extensions are native programs, in Blood or Roc. Plugins are text files, in Goblish or
      Roc, which [Pinfeather](https://github.com/ddombrow/pinfeather) runs without Roc being installed. The core knows plugins
      and extensions, and never the language, so any one of them could be dropped.
      - [x] What the plugin host does for a language is behind one interface (`src/runtimes.blood`), and only a language's own
            files use its package, which a test checks
      - [x] The same cases for each language on both paths (`src/contract_tests.blood`): all that can be said both ways, a crash and
            a script that never ends
      - [x] Plugins in Roc, with Pinfeather behind the same interface and one copy of the platforms for both paths
      - [x] What a script may do and hold, measured: an endless one in Roc runs out in 1.5 s at most, and goblin waits for 5
      - [ ] Later, Lua, with Blood's own package. It needs the line of a mistake first
- [x] **Events:** plugins and extensions can listen for what happens: all that Helix's own events are for, and saving, focus and git.
      They run once you've stopped typing, in a host of their own, and can show notes and a few words in the status line and have
      something remembered. Only the one before saving can change the text (`src/events.blood`).
- [ ] **Installing:** `:plugin-install`, which shows the source and the permissions. Before that, what crosses over to
      plugins has to stay the same from one goblin to the next.

Opening files comes with the pickers in step 5. Running another command is left out, as nothing needs it yet and a plugin
could use it to do what only another plugin may.

## 5. Several files, and pickers

- [x] Core: several open files, `gn` `gp` `ga` `gm`, `:bc`, jumps between them, and unsaved work kept for each
- [x] Core: a picker, which is a list, fuzzy matching and a preview, for files (`space f`) and open files (`space b`).
      These were meant to be plugins, but plugins can't read files, on purpose.
- [x] Core: the same for text in files (`space /`)
- [x] Core: and for commands (`space ?`), with their keys, and plugins' among them

This is the point where goblin is usable for a whole project.

## 6. Languages

- [x] Rust, Python and TypeScript, with their scanners written in Blood. The trees are the same as those of the C
      versions in every file tried, about 1,400 of them.
- [x] Markdown, TOML and YAML, the same way
- [x] One language in another, such as Rust in a macro call, or code in Markdown
- [ ] The same for selecting by syntax, and for going to functions and the like
- [x] Shell, HTML and CSS, the same way. SCSS has a grammar of its own, which goblin doesn't have.
- [ ] Highlighter plugins that can follow strings and comments over several lines
- [x] Indentation, by language
- [ ] Themes

## 7. Language servers

The largest piece, and the best test of the plugin API. The aim is for the protocol to be an extension, with the core
only running the server and drawing what comes back.

- [x] Extensions that keep running, are sent events and may talk to a server, unlike the others, which start
      afresh for each command. This one is written in Blood.
- [x] Core: marks beside and under the text
- [x] Extension: problems (`]d`), `gd` and hover (`space k`), with a server for each project
- [x] Core: a small popup, for hover
- [x] Completion, with what it changes elsewhere, such as imports
- [x] Completion of words in open files and of paths
- [x] Completion with places to fill in (snippets)
- [x] Core: marks beside the text for what has changed since the last commit, `]g` and `[g`, and `:reset-diff-change`
- [x] Selecting a change (`mig`), and a list of the files that have changed (`space g`)
- [x] `gr`, `gi`, `gy` and `gD`, with a list to choose from if there are several places
- [x] Rename (`space r`), in all files that use a name
- [ ] Rename where files have to be renamed too, as for a module in Rust
- [x] Code actions (`space a`)
- [ ] Code actions when a file is saved, such as sorting its imports
- [x] Help with a function's arguments while you type them
- [x] Lists of problems (`space d`, `space D`) and of names (`space s`, `space S`)
- [x] The names in a file without a server, by what's known of its syntax, as Helix has them
- [x] Formatting: `:format`, `=` where a server can do part of a file, and `auto-format` for when it's saved
- [ ] Then the host for plugins in Goblish as an extension like that, written in Blood and using Goblish as it is. The core is left
      with one kind of thing outside it, and another language can be added without changing it.

If typing can't stay quick this way, the protocol moves to the core and the choices about it stay in the extension.

## Not part of basic parity

Split windows, the debugger, soft wrap, the mouse and Windows. All welcome later. Splits are the likeliest to be missed.

## Rules along the way

- **Speed:** run `tools/bench.py` before and after each step. No plugin may run while a letter is being typed, except
  for colours, which have half a second before they're switched off.
- **Helix is the reference:** turn on its skipped tests as features arrive. Where goblin differs on purpose, say so in
  the code.
- **A plugin can always fail:** it may lose its own answer, never your text.
