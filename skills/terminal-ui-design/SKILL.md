---
name: terminal-ui-design
description: >
  Design or review a terminal interface (CLI commands and their output, inline live regions, or
  full-screen TUIs) against a low-capability floor and clig.dev, ending in a traced pass/fail
  checklist.
argument-hint: "[CLI or TUI to design or review — a path, a command to run, a screenshot, or a description]"
disable-model-invocation: true
---

# Terminal UI design

A terminal UI draws on a grid of cells that belongs to the user. Their font decides how wide a glyph
is, their theme decides what "red" looks like, their terminal and multiplexer decide which keys
arrive, and their window can be any size. A well-designed TUI works *with* that terminal instead of
overriding it, and keeps working when every enhancement is stripped away.

The leading idea is the **floor**: the baseline environment where the design must work fully.
Below it the design degrades in stated steps and never crashes. Design for the floor first, then
layer enhancements that are detected or opted into, each with a floor fallback. Most TUI defects
are floor failures that the author never saw because their own terminal was big, dark, truecolor
and outside tmux.

Terminal interfaces come in three **surfaces**: plain line output (most CLIs), inline (a live region
under the prompt, with finished lines committed to scrollback), and full-screen (the alternate
screen). Most tools should be plain or inline, and even full-screen apps need a plain surface for
pipes, CI and agents. Every surface starts from the **command surface**: the commands,
arguments, flags, environment variables and config keys people and scripts type.

This skill covers design decisions in terms of the terminal itself (cells, streams, escape
sequences, keys), whatever the language or framework. Once you know the project's stack, read
[references/frameworks.md](references/frameworks.md) for how its libraries map onto these rules;
it has a section per ecosystem, so read only the one that applies.

## Sources of truth

[clig.dev](https://clig.dev/) (Command Line Interface Guidelines) is the authority. When sources
disagree, follow clig.dev. Where it is silent, use, in order: the Heroku CLI style guide and 12
Factor CLI Apps; POSIX Utility Syntax Guidelines and GNU Coding Standards for argument syntax; the
GitHub CLI Primer guidelines. Tools such as lazygit, k9s, htop, gh and kubectl are exemplars that
show a rule working, never the rule itself. [references/sources-checklist.md](references/sources-checklist.md)
turns these sources into checkable items with ids.

## The default floor

Unless the user states otherwise, the design must hold up under all of these at once:

- **80×24** cells, plus a defined behaviour below the stated minimum size.
- **ANSI 16 colours** taken from the user's theme, on a **light or dark** background.
- **`NO_COLOR`**: no colour, but bold, reverse and underline still work.
- A **legacy keyboard** (no kitty protocol) **inside tmux**: no `ctrl+i`≠`tab`, no `shift+enter`,
  no key-release events, and a delay on bare `esc`.
- **Box-drawing characters** in a UTF-8 locale, with an ASCII fallback for non-UTF-8 and
  ambiguous-wide setups; no Nerd Font, and no emoji in layout-critical cells.
- **Output that is not a TTY**: no TUI, no animation, plain lines.
- **A screen reader or magnifier** following the hardware cursor.

Treat truecolor, mouse, icons, kitty keys, synchronized output (mode 2026), grapheme widths
(mode 2027) and background detection as enhancements.

## Designing a terminal interface

1. **Choose the surface for each command or view**: plain, inline or full-screen. Pick the
   smallest surface that serves the task: plain, then inline, then full-screen. Record why, and
   say what happens when stdin or stdout is not a TTY. Read
   [references/rendering-and-feedback.md](references/rendering-and-feedback.md) for the trade-offs.
2. **Shape the command surface** (any tool with commands or flags): word order and verb
   vocabulary, arguments vs flags, standard flag names, settings precedence, exit codes, dry-run,
   and a migration path for every rename. Read
   [references/command-design.md](references/command-design.md).
3. **Order the principles.** Write 3–5 principles in priority order, to settle later conflicts.
   Without a reason to differ, use lazygit's order: discoverability, simplicity, safety, power,
   speed. Safety and simplicity are the default; power goes behind a second key, flag or config.
4. **Lay out the output.**
   - *Plain and inline*: write before/after **transcripts** of each core journey at 80 columns, at
     ~50 columns, piped, and under `NO_COLOR`, and mark each line as result, status, diagnostic
     or guidance. Read [references/cli-output.md](references/cli-output.md).
   - *Full-screen*: draw ASCII mockups at three sizes, roomy (e.g. 120×40), the floor (80×24) and
     the minimum you support (e.g. 60×16), plus the "too small" screen. Fix chrome rows first,
     give the rest to content, and give each pane a minimum size and a place in the **drop
     order**. Read [references/layout.md](references/layout.md); it also covers borders, spacing
     and glyph widths, which apply to every surface.
5. **Define the interaction.**
   - *Plain and inline*: flags for every input, prompts only on a TTY, confirmations by severity,
     next-step hints, exit codes, `--json`/`--plain`. See
     [references/cli-output.md](references/cli-output.md).
   - *Full-screen and inline pickers*: a keymap table (key, aliases, action, scope, shown in
     footer?) and how focus is shown without colour. Read
     [references/keys-and-focus.md](references/keys-and-focus.md); it also covers help footers,
     overlays, mouse use and confirmations.
6. **Assign colour roles.** State the colour strategy (follow the user's palette or own it), then
   produce a role table: role, ANSI 16 slot, attributes, non-colour cue, and light/dark values if
   you use truecolor. Read [references/colour-and-type.md](references/colour-and-type.md). For
   plain output, the roles are kinds of thing (see
   [cli-output](references/cli-output.md#hierarchy-without-a-screen)).
7. **Inventory states.** For every pane (full-screen) or command (plain/inline), specify loading,
   empty, filtered-to-nothing, error, partial or stale, busy and interrupted. For commands, give
   for each state the exact lines printed, the stream and the exit code (e.g. empty result: stdout
   empty, hint on stderr, exit 0). Pick the progress indicator for each long operation by its
   expected duration. See [references/rendering-and-feedback.md](references/rendering-and-feedback.md).
8. **Plan accessibility**: where the hardware cursor sits, a linear (screen-reader) mode, reduced
   motion. Read [references/accessibility.md](references/accessibility.md).
9. **Check the design against itself.** Run
   [`scripts/check-mockups.py`](scripts/check-mockups.py) `DESIGN.md`: every mockup and transcript
   fits the size it claims (state the size in the block's heading or the line above it). Then
   compare every mockup and example with your own rules: each footer against the footer rule and
   the keymap, each key shown against its keymap meaning in that scope, each status glyph against
   the glyph set, each example stream and exit code against the state inventory. The design's
   examples are what users and implementers copy, so a mockup that breaks the spec wins over the
   spec. Fix every mismatch.
10. **Run the checklist below** against the design. Mark every item pass, fail or n/a.

**Done when** the design states each surface and its non-TTY behaviour; has a synopsis table for
the command surface (if any); lists the ordered principles; has transcripts (plain/inline) or three-size mockups plus the too-small state
(full-screen); has the interaction spec (flags and prompts, or a keymap table), a colour strategy
and role table, a state inventory and an accessibility plan; `check-mockups.py` reports no failures; and has checklist results where every
fail is either fixed or justified in one line. Mark checklist groups whose scope excludes the
surface as n/a.

## Reviewing a terminal interface

1. **Find the facts**: the command surface (every command, flag, env var and config key, from the
   parser definitions), the framework and version, which stream each kind of output goes to
   (stdout, stderr or `/dev/tty`), the surface of each command, where key bindings and styles are
   defined. Done when each fact is written down with a `file:line`.
2. **Probe the command surface.** For a CLI, run
   [`scripts/probe-cli.sh`](scripts/probe-cli.sh) `[--group SUB]... [--safe-cmd "ARGS"] APP`,
   naming each command group with `--group` and, optionally, one read-only command with
   `--safe-cmd` (it is run piped, under `NO_COLOR`, with stdin from `/dev/null` and interrupted).
   It checks the automatable items in the sources checklist and prints them by id; `--help`
   shows the rest of its options.
   Done when every probe result is recorded.
3. **Run it across the floor.** A detached tmux session gives you a real TTY at a fixed size and a
   text capture you can read:

   ```sh
   tmux new-session -d -s t -x 80 -y 24 'APP ARGS'; sleep 1
   tmux capture-pane -t t -p          # add -e to keep colours and attributes
   tmux resize-window -t t -x 60 -y 16; tmux capture-pane -t t -p
   tmux send-keys -t t '?' ; tmux capture-pane -t t -p
   tmux kill-session -t t
   ```

   Repeat at 40×12 and 20×5 (it must not crash), and with `NO_COLOR=1`, `TERM=dumb`,
   `APP | cat` (stdout not a TTY) and `APP </dev/null` (stdin not a TTY). Also try
   `LANG=ja_JP.UTF-8`: some width libraries then treat box-drawing as double width. Check a light
   theme by reading the styles: which colours assume a dark background?

   For plain output, run each command in the tmux session at 80 and 50 columns (`COLUMNS` alone is
   ignored by tools that query the terminal). Separate the streams: `APP >out 2>err; echo $?`,
   then `cat -A out err`; `out` must hold only data, with no escapes or `\r`. Also check
   `NO_COLOR=1`, `APP --json | jq .` and `APP --no-input </dev/null` (it must fail naming the
   flag, with the documented exit code).

   Done when you hold a capture for every size and environment listed (80×24, 60×16, 40×12, 20×5,
   `NO_COLOR`, `TERM=dumb`, piped stdout, stdin from `/dev/null`, `ja_JP`), or a note why it could
   not run.
4. **Walk the checklist.** For each item record pass/fail/n/a with evidence (capture excerpt,
   probe output or `file:line`) and the source ids it traces to; for each fail also a concrete
   fix.

**Done when** every checklist item is marked pass, fail or n/a with evidence, and findings are
ordered by severity: broken at the floor (crash, unreadable, stuck, garbage in pipes) first, then
misleading (colour-only meaning, wrong state, hidden destructive action), then polish.

## Checklist

Each item names the rule. The tag after each group name is its scope; mark the group n/a when the
surface is outside it. The reference after each group explains why and how.

**Command surface** (any tool with commands or flags; [command-design](references/command-design.md))
- [ ] One word order (noun-verb or verb-noun) and one verb vocabulary across all commands; no
      near-synonym commands, no catch-all subcommand, no inferred prefix abbreviations.
- [ ] Positional arguments only for the one obvious operand (or several of the same kind); every
      other input is a flag. `-` means stdin and `--` ends options.
- [ ] Every short flag has a long form; standard names keep their standard meanings (`-h`, `-n`/
      `--dry-run`, `-f`, `-q`, `-o`, `--json`, `--no-input`, `--version`); booleans that config or env
      can set have `--no-X`; flags work in any order, last one wins.
- [ ] Settings resolve flags > env > project config > user config > system config > default, the
      same for every key, and the tool can show where a value came from. Secrets come from a
      file or stdin, never a flag or env var.
- [ ] Every command that changes things has a dry run or plan; without a TTY or approval flag,
      destructive commands fail closed.
- [ ] Renamed or removed commands and flags keep working as deprecated aliases with a warning that
      names the replacement.

**Surface and non-TTY** (all surfaces; [rendering-and-feedback](references/rendering-and-feedback.md))
- [ ] Each command's surface (plain, inline or full-screen) and its non-TTY behaviour are recorded
      with a reason, and plain is used unless live updates or navigation are needed. Alt-screen
      apps offer a way to get content into scrollback, a pager or `$EDITOR`; inline apps keep the
      live region bounded and commit finished lines.
- [ ] A TUI, prompt or animation starts only when the relevant stream is a TTY. Every prompt has a
      flag equivalent, and `--no-input` (or a non-TTY stdin) fails with a message naming the flag
      ([prompts](references/cli-output.md#inline-prompts)).
- [ ] Data goes to stdout; progress, prompts and diagnostics go to stderr (or `/dev/tty`). Output
      is the same data whether or not it is a TTY; only the presentation changes.
- [ ] `--help` and `--version` work without starting the UI.

**Text output** (plain and inline; [cli-output](references/cli-output.md))
- [ ] Each command ends with an outcome summary and, where useful, 1–3 copy-pasteable next-step
      commands. Hints stay out of piped stdout.
- [ ] Output is grouped by one named unit (repository, file, service), with indentation carrying
      the structure, so it reads the same under `NO_COLOR` and without bold.
- [ ] Tables have one record per line, a header, no box borders, and aligned columns. Truncation
      happens only on a TTY and a flag shows full values.
- [ ] A long operation keeps one live status line on a TTY and prints milestone lines otherwise;
      pipes get only whole lines, with no `\r` frames or escapes. Logs from dependencies stay out
      of default output.
- [ ] `--json` or `--plain` exists for every command that prints data; `-q`/`-v` exist for every
      command with status output. Exit codes are documented and distinguish usage errors from
      failures.
- [ ] Usage errors show the relevant usage line, point to `--help` and suggest close matches.

**Layout and resize** (full-screen; inline live regions: width only; [layout](references/layout.md))
- [ ] Usable at 80×24. Below the stated minimum it shows a too-small message with current and
      needed size; at 20×5 it does not crash or garble.
- [ ] Chrome (header, footer, status) has fixed rows; content panes fill the rest, each with a
      minimum size. When space runs out, whole panes collapse or hide in a stated drop order
      instead of every pane shrinking until unreadable.
- [ ] Layout is recomputed from the current size on every resize; nothing renders against an
      unknown or 0×0 size (some frameworks report size only after start).
- [ ] Panes show position and scope in their titles: item count, "n of N", active filter.
- [ ] Numbers are right-aligned with fixed decimals; truncation is visible (`…`) and measured in
      display cells.

**Glyphs** (all surfaces; [layout](references/layout.md#glyph-width))
- [ ] Widths are measured in display cells with a width library, not with string length, byte
      count or code-point count.
- [ ] Borders, table cells and fixed columns hold no emoji ZWJ sequences, flags, skin tones or
      VS16.
- [ ] Nerd Font icons are opt-in, followed by a space, with a plain fallback. Borders use
      characters that are 1 cell in the active width setting, with an ASCII fallback.

**Focus** (full-screen and inline pickers; [keys-and-focus](references/keys-and-focus.md#focus))
- [ ] Exactly one region has focus at any time, shown by at least two cues, at least one of them
      neither colour nor bold (border style or weight, marker glyph, reverse video).
- [ ] Unfocused panes keep their selection visible in a dimmer style.
- [ ] Changing focus leaves the layout unchanged, cell for cell.
- [ ] The current mode (insert, filter, search, visual) is visible as text.

**Keys and discoverability** (full-screen and inline pickers; [keys-and-focus](references/keys-and-focus.md))
- [ ] Arrows, PgUp/PgDn and Home/End always work; vim keys (`j/k`, `g/G`, `/`, `n/N`) are aliases,
      not replacements.
- [ ] `ctrl+c` always quits (or interrupts, then quits on a second press). `esc` backs out one
      level and never silently quits from the root. `q` quits from the root or closes the current
      view, and types a literal `q` in text fields.
- [ ] `?` shows help for the current context. The footer is one row: active-mode escape hatches,
      then 3–8 focused-pane bindings, then unused globals, ending with `? help`; overflow is
      truncated with `…` or behind an expand toggle, never wrapped.
- [ ] Each action has a key that legacy terminals send distinctly: no two actions share `ctrl+i`
      and `tab`, `ctrl+m` and `enter`, `ctrl+[` and `esc`, or `ctrl+h` and `backspace` (`tab`
      itself is fine). Every action is reachable without `shift+enter`, key release or an F-key.
- [ ] Text inputs keep readline keys (`ctrl+a/e/k/u/w`); global single-letter keys are suspended
      while typing.
- [ ] Footer, help overlay and docs come from one binding registry. Disabled actions explain why.
- [ ] Mouse is optional, and capture can be turned off so native text selection works
      ([mouse](references/keys-and-focus.md#mouse)).

**Colour and attributes** (all surfaces; [colour-and-type](references/colour-and-type.md))
- [ ] Every meaning carried by colour is also carried by a glyph, word, attribute or position (the
      [status glyph set](references/colour-and-type.md#contrast-and-colour-only-meaning), `+`/`-`
      in diffs, `>` or reverse for selection).
- [ ] Readable with ANSI 16 on both light and dark themes: no blue text on dark, no yellow text on
      light, and no reliance on bright-black being grey.
- [ ] One colour strategy (follow the palette or own it) is chosen and stated.
- [ ] Under follow-the-palette, the main canvas uses the default background; under
      own-the-palette, a tested 16-colour theme exists. Wherever a background is painted, the
      foreground is set too, and text reaches 4.5:1 contrast.
- [ ] Respects `NO_COLOR` (non-empty), `TERM=dumb`, a non-TTY stream and `--color=auto|always|never`,
      decided per output stream.
- [ ] Truecolor and 256-colour values have hand-picked fallbacks for the key roles. The light/dark
      choice has a manual override.
- [ ] Emphasis that must survive uses reverse or underline, or pairs bold, faint or italic with
      another cue.

**States and feedback** (all surfaces; "pane" means a command's output for plain; [rendering-and-feedback](references/rendering-and-feedback.md))
- [ ] Something appears within 100 ms of start and of every keypress.
- [ ] Work over ~1 s shows a labelled busy state. Past ~10 s with a known total it shows a count or
      bar, plus an ETA once it is stable
      ([progress](references/rendering-and-feedback.md#progress-and-spinners)). Stalled progress
      still shows movement.
- [ ] Each pane or command distinguishes loading, empty, filtered-to-nothing and error, says what
      to do next, and (for commands) exits with a code that matches the state.
- [ ] Errors say what failed and how to fix it, with the fix last, in the
      [format for the surface](references/cli-output.md#help-and-usage-errors). Line output prints
      them to stderr and exits non-zero; full-screen apps show routine messages transiently and
      levelled, and use a modal only for errors that need acknowledgement.
- [ ] Logs hidden behind progress on success are shown on failure. Concurrent tasks get one live
      row each on a TTY; off a TTY they write whole lines through one writer, each prefixed with
      its unit, never partial or mixed lines.

**Rendering** (inline and full-screen, except where marked; [rendering-and-feedback](references/rendering-and-feedback.md#flicker))
- [ ] Each frame goes out in one write without a full clear (clear only on resize or `ctrl+l`),
      inside synchronized output where detected.
- [ ] Redraw rate matches the data (dashboards about 1–2 s; spinners about 5–12 fps); a pause key
      exists for live views.
- [ ] Every terminal mode enabled is restored on exit, crash (panic or uncaught exception),
      `SIGTERM`/`SIGHUP` and `ctrl+z`.
- [ ] (plain and inline) Line CLIs with a live status line or hidden cursor handle
      `SIGINT`/`SIGTERM`: erase or finalise the status line, show the cursor, print a one-line
      interrupted message to stderr, and exit 130 for `SIGINT` (128+n for signal n)
      ([status lines](references/cli-output.md#status-lines-and-progress)).

**Accessibility** (all surfaces; cursor item: inline and full-screen; [accessibility](references/accessibility.md))
- [ ] After every frame, the hardware cursor sits on the focused element (input caret or selected
      row). Every repaint, including status bars and spinners, ends with the cursor back on the
      focused element.
- [ ] A linear mode exists, turned on by any of `--accessible`, a non-empty `MYAPP_ACCESSIBLE`, a
      config setting or `TERM=dumb`: no redraws, labelled lines, numbered choices, typed confirmations (`y`/`n`, or
      the name for severe actions).
- [ ] Animation can be turned off (a `MYAPP_ANIMATIONS=none`-style setting) and is replaced by
      static status text.

**Safety** (all surfaces; [keys-and-focus](references/keys-and-focus.md#confirmation))
- [ ] Confirmation follows the
      [severity table](references/keys-and-focus.md#confirmation), including its bypass flag
      (`--yes` for moderate, `--confirm=NAME` for severe). Each confirmation names the target and
      the consequence.
- [ ] In destructive dialogs the default focus is on Cancel.

## References

- [references/sources-checklist.md](references/sources-checklist.md): every clig.dev guideline (plus
  Heroku, 12 Factor, POSIX/GNU additions) as an item with an id, a source link and a test method;
  [scripts/probe-cli.sh](scripts/probe-cli.sh) runs the automatable ones.
- [scripts/check-mockups.py](scripts/check-mockups.py): measures every fenced mockup or transcript
  in a design document against its stated size, in terminal cells.
- [references/command-design.md](references/command-design.md): command structure, arguments,
  flags, dry run and plan/apply, settings precedence, exit codes, compatibility, agents.
- [references/cli-output.md](references/cli-output.md): line-oriented output: hierarchy, tables,
  width, status lines, next-step hints, verbosity and agents, help, inline prompts.
- [references/layout.md](references/layout.md): the grid, density, pane patterns, resize and
  degradation, borders and spacing, glyph width.
- [references/keys-and-focus.md](references/keys-and-focus.md): focus model, key conventions,
  legacy key limits, footers, help overlays, mouse use, confirmations.
- [references/colour-and-type.md](references/colour-and-type.md): colour strategy, tiers and
  detection, light/dark, `NO_COLOR` and its relatives, contrast, attribute support.
- [references/rendering-and-feedback.md](references/rendering-and-feedback.md): inline vs
  alt-screen, non-TTY output, latency, progress and spinners, states, flicker, terminal restore.
- [references/accessibility.md](references/accessibility.md): screen readers and the hardware
  cursor, linear mode, reduced motion.
- [references/frameworks.md](references/frameworks.md): how Go (Bubble Tea, Lip Gloss), Rust
  (Ratatui), Python (Textual, Rich), JS (Ink) and Java (picocli, JLine) map onto these rules. Read
  only the section for the project's stack.
