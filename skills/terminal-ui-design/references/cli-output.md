# Line-oriented CLI output

Most terminal programs never take over the screen. They print lines, sometimes keep one live
status line, and exit. Their output is still a UI, designed with the same tools as a full-screen
app: hierarchy, alignment, a few colours with non-colour cues, and states. It must also survive
pipes, scripts, CI logs and agents.

## Contents
- [Design steps for text output](#design-steps-for-text-output)
- [Hierarchy without a screen](#hierarchy-without-a-screen)
- [Tables, lists and detail views](#tables-lists-and-detail-views)
- [Width](#width)
- [Status lines and progress](#status-lines-and-progress)
- [Next steps and hints](#next-steps-and-hints)
- [Verbosity and audiences](#verbosity-and-audiences)
- [Help and usage errors](#help-and-usage-errors)
- [Inline prompts](#inline-prompts)
- [Sources](#sources)

## Design steps for text output

1. **List the commands and their journeys.** For each core journey (e.g. list → show → run → inspect
   → fix), write the sequence of commands a first-time user types.
2. **Write before/after transcripts** for each command: on a TTY at 80 columns, at ~50 columns,
   piped (`| cat`), and under `NO_COLOR`. Transcripts are the mockups of a text UI.
3. **Mark what each line is for**: result (data, on stdout), status (progress, on stderr),
   diagnostics (warnings and errors, on stderr), guidance (next steps). Each kind gets one
   consistent shape.
4. **Specify the long-running output**: the live status line on a TTY, the milestone lines off a
   TTY, and the final summary.
5. **Specify the machine surfaces**: `--json` schema, `--plain`, exit codes.

## Hierarchy without a screen

- **Lead with the answer, end with the summary.** Long output scrolls, so the last lines are what
  people see when the command ends. Put the outcome and the next action last, and put the most
  important part of an error at the end (clig.dev).
- **Group by the unit users think in** (repository, file, service) with a header line, and indent
  details under it by 2 spaces. Use blank lines between groups, not between every line.
- **Three levels are enough**: bold or plain for primary, default for detail, faint for secondary
  (paths, ids, timings). Bold and faint degrade to plain text, so make the indentation carry the
  structure.
- **Symbols as status prefixes**, taken from the one status glyph set in
  [colour-and-type](colour-and-type.md#contrast-and-colour-only-meaning), always paired with a
  word in the line, and used sparingly: too many emoji make a tool look cluttered or toy-like
  (clig.dev). Outside a UTF-8 locale, use that set's ASCII fallback words.
- **A consistent colour per kind of thing** (Heroku: apps magenta, config vars green), with red and
  yellow reserved for errors and warnings. Colour is decoration on top of words; the line must
  still make sense without it. Record these kinds in the role table (see
  [colour-and-type](colour-and-type.md#colour-roles)).
- **Report every change of state** in one line: what changed, where, how much (clig.dev:
  "If you change state, tell the user").

```text
service-a  ✓ 17 files changed
  src/app/main.ext                   +4 -2
  config.toml                        +1 -1
service-b  ! 2 changes need review
  deps.lock                          dependency version is a variable: ${base_version}

✓ 2 repositories · 18 files changed · 2 items need review
Next: rewrite run show --worklist
```

## Tables, lists and detail views

- **Tables**: one record per line with a header row, so `grep` keeps whole records (Heroku:
  "grep-parseable, not necessarily awk-parseable"). Separate columns with two or more spaces, no
  box borders (they cost width and break copy and grep). Right-align numbers and left-align text.
  Put the identifier users will type next in the first column.
- **Long lists**: sort them predictably and say how many there are, how many are shown and how to
  see the rest (`Showing 20 of 312 · --all to show everything · --filter WORDS`).
- **Detail views** (`show` commands): aligned `Label: value` lines grouped under headings, with
  prose wrapped to the width and long lists indented under their label.
- **Truncation** happens only on a TTY, with a visible `…`, and a flag shows full values. When
  piped, never truncate data.
- **Stable shapes.** Once released, human output becomes something people grep. Adding columns or
  lines is fine; changing existing ones breaks scripts (Heroku). Scripts belong on `--json`, so
  point them there.

## Width

- Take the width from the terminal (ioctl) or `COLUMNS`, only when the stream is a TTY. Many
  width libraries read only the ioctl, so check narrow transcripts in a real terminal of that
  size, not with `COLUMNS=` alone. Cap prose
  at ~80–100 columns even on wide terminals, since long lines are hard to read.
- Off a TTY, don't wrap or truncate data; wrapping is the reader's job there.
- Design transcripts at 80 columns and check them at ~50, where columns must drop or the layout
  must switch to `Label: value` blocks.
- Measure widths in display cells, not bytes (see [layout](layout.md#glyph-width)).

## Status lines and progress

- **One live status line** on a TTY (stderr): rewrite it in place with `\r` and erase-line
  (`CSI K`), and keep it shorter than the width, since a wrapped status line can't be erased
  cleanly. When a step finishes, replace the status line with a permanent result line.
- **Off a TTY**, print milestone lines instead: start, each phase, every N items or N seconds,
  done. Never print `\r` frames into a log.
- **Action format** (Heroku): `Resolving dependencies for service-a... done`, with `done` replaced
  by the result or `failed`.
- Choose the indicator by duration exactly as in a TUI
  ([rendering-and-feedback](rendering-and-feedback.md#progress-and-spinners)): a static label at
  once, a spinner after ~1 s, and past ~10 s with a known total a count or bar, plus an ETA once it
  is stable.
- **Interleaving.** On a TTY, concurrent work uses a small inline live region with one row per
  unit and commits results as each unit finishes. Off a TTY, it writes whole lines through one
  writer, each prefixed with its unit (`[service-b] …`), never partial or mixed lines.
- **Interrupts** (plain and inline). `ctrl+c` arrives as a real `SIGINT`. On `SIGINT` or
  `SIGTERM`, erase or finalise the status line, show the cursor if it was hidden (`?25h`), print a
  one-line interrupted message to stderr, and exit 130 after `SIGINT` (128+n for signal n; see
  [rendering-and-feedback](rendering-and-feedback.md#terminal-state-signals-and-resize)).
- Detailed logs follow the logs-on-failure rule in
  [rendering-and-feedback](rendering-and-feedback.md#progress-and-spinners); when they are not
  shown, keep them behind `-v` or in a log file whose path the summary prints.

## Next steps and hints

Suggesting the next command is one of the most useful things a CLI can print (clig.dev: "Suggest
commands the user should run").

- Print at most 1–3 hints, after the summary, in a fixed shape (`Next:` or `What to do next:`), as
  complete copy-pasteable commands with arguments quoted for the shell and context flags
  (`--path`) included.
- Hints depend on the outcome: a failure suggests the fix, a success the next journey step.
- Send hints to stderr, or omit them when stdout is not a TTY, so they never pollute piped data.
  Keep a flag or env var to silence them for experienced users and agents if they are long.

## Verbosity and audiences

| Mode | Audience | Content |
|---|---|---|
| default | a person at a terminal | results, concise status, summary, hints |
| `-q` / `--quiet` | scripts that only need the exit code or data | errors only |
| `-v` / `--verbose` | debugging users | per-step detail, timings, paths |
| `--debug` | bug reports | traces and stack traces |
| `--json` / `--plain` | scripts and agents | stable, decoration-free data |

- Don't prefix normal stderr lines with log levels (`INFO`, `WARN`) unless in verbose mode
  (clig.dev). Logs from dependencies must not leak into default output.
- **Agents** are a real audience. They run without a TTY, read every byte, and pay for noise. With
  no TTY: no ANSI, no spinners, no `\r`, deterministic ordering, stable wording, `--json` where
  data is structured, and exit codes that distinguish failure kinds. Next-step hints written as
  exact commands work well for agents too.

## Help and usage errors

- `--help` lists **examples first**, then usage, then options grouped by task, in 80 columns.
  `-h` may be a short form. `--help` goes to stdout and exits 0 (GNU).
- A bare command group (`tool sub`) prints a short usage list of its verbs, not a wall of text.
- **Usage errors** name the problem, show the one relevant usage line and point to `--help`. Exit
  with a distinct code (commonly 2). Suggest the likely intended word on typos.
- **Error format.** This is the one rule for error text on every surface. In all of them, say
  what failed and put the fix last.

  | Surface | Format | Example |
  |---|---|---|
  | Full-screen (inside the TUI) | no program prefix, capital first letter, no final period | `Cannot open config.toml: permission denied` |
  | Plain, stderr on a TTY or not | `tool: message`, lowercase, no final period (GNU) | `tool: cannot open config.toml: permission denied` |
  | Linear mode | `error:` label, like every other labelled line | `error: cannot open config.toml: permission denied` |

- Keep exit codes documented and stable. Avoid 126, 127 and 128+n for your own failure kinds; use
  128+n only to report death by signal n (e.g. 130 after `ctrl+c`).

## Inline prompts

- Prompt only when stdin is a TTY and the input is missing. Every prompt has a flag (clig.dev:
  "Never require a prompt"). `--no-input`, or a stdin that is not a TTY, turns missing input into
  an error that names the flag: `tool: --recipe is required when not running interactively`.
- A missing required choice can open an inline picker (filter as you type, Enter accepts, `esc`
  cancels) that disappears after use and echoes the chosen value as a normal line, so scrollback
  shows what was chosen. Print the equivalent non-interactive command so users learn it.
- Confirmations follow severity (see [keys-and-focus](keys-and-focus.md#confirmation)); the default
  answer is the safe one (`[y/N]`).
- Prompt libraries differ in whether they fall back to plain line prompts; check (see [frameworks](frameworks.md)).

## Sources

- clig.dev (output, errors, help, interactivity, robustness): https://clig.dev/
- Heroku CLI style guide: https://devcenter.heroku.com/articles/cli-style-guide
- GNU Coding Standards (errors, --help/--version, device independence): https://www.gnu.org/prep/standards/html_node/Errors.html,
  https://www.gnu.org/prep/standards/html_node/User-Interfaces.html
- POSIX utility syntax guidelines: https://pubs.opengroup.org/onlinepubs/9799919799/basedefs/V1_chap12.html
- Exit codes: https://tldp.org/LDP/abs/html/exitcodes.html
- NN/g progress indicators: https://www.nngroup.com/articles/progress-indicators/
