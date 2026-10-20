# Rendering, feedback and states

## Contents
- [Choose the surface](#choose-the-surface)
- [When the stream is not a TTY](#when-the-stream-is-not-a-tty)
- [Latency](#latency)
- [Progress and spinners](#progress-and-spinners)
- [States](#states)
- [Messages and errors](#messages-and-errors)
- [Flicker](#flicker)
- [Terminal state, signals and resize](#terminal-state-signals-and-resize)
- [Sources](#sources)

## Choose the surface

| Surface | Choose when | Costs |
|---|---|---|
| Full-screen (alt screen, `?1049h`) | Dashboards, editors, browsers, long interactive sessions | Content vanishes on exit; terminal search (Cmd+F, tmux search) and scrollback can't see it; mouse capture breaks native selection |
| Inline (live region under the prompt) | Progress for a command, short pickers and prompts, anything whose result should stay in scrollback | Live region must stay small; resizes can garble anything outside the managed region |
| No TUI (plain lines plus flags) | Not a TTY, CI, agents, scripts, linear mode | No live updates |

- **Full-screen apps** should offer a way to get content out: write it to scrollback on exit, open
  it in a pager or `$EDITOR`, or provide an export key. For mouse capture see
  [keys and focus](keys-and-focus.md#mouse).
- **Inline apps** keep the redrawn region bounded (a few lines) and commit finished lines to
  scrollback, where they are never touched again (library support: [frameworks](frameworks.md)).
  Decide whether the final frame stays after exit (usually yes for a summary) or is cleared
  (pickers).
- A full-screen picker that returns a result (fzf-style) draws on stderr or `/dev/tty` and writes
  only the selection to stdout, so `$(pick)` works.
- One program can use different surfaces per command: inline for a quick prompt, full-screen
  for browsing.

## When the stream is not a TTY

- **Don't draw.** No live region, spinners, cursor movement or `\r` redraws. No colour unless
  forced (see [colour and type](colour-and-type.md#turning-colour-off-and-on)). clig.dev:
  otherwise "progress bars turn into Christmas trees in CI logs".
- **Don't go silent.** Print occasional plain lines instead: start, milestones (each phase, or
  every N items or N seconds), done, summary. Libraries such as indicatif hide bars entirely off a
  TTY, so add these lines yourself.
- **Keep streams apart.** Data goes to stdout; progress, prompts and diagnostics go to stderr. The
  data is identical with or without a TTY; only presentation changes (GNU: don't make behaviour
  depend on the output device).
- **Never require a prompt.** Rules in [CLI output](cli-output.md#inline-prompts).
- **Machine output.** Offer `--json` (stable schema) and `--plain` (one record per line, no
  decoration, safe for grep and awk) next to any interactive view. Keep human output stable too
  (see [CLI output](cli-output.md#tables-lists-and-detail-views), "Stable shapes").

## Latency

Nielsen's limits apply directly:

| Delay | Requirement |
|---|---|
| ≤ 100 ms | Key echo, cursor movement, focus change, first frame on start. Feels instant. |
| ≤ 1 s | Flow uninterrupted. Past this, show a busy state. |
| ≤ 10 s | Attention holds. Past this, show progress as in [Progress and spinners](#progress-and-spinners). |

clig.dev: print something within 100 ms, and print before a network request, not after. Draw a
first frame (even a skeleton or "Loading repositories…") before any blocking work. Never block the
input loop on I/O: run work asynchronously and keep keys responsive, `ctrl+c` above all.

## Progress and spinners

Choose by expected duration and what you know. The rule past ~10 s with a known total: a count or
bar, plus an ETA once it is stable.

| Situation | Show |
|---|---|
| < 1 s | Nothing animated. A looping animation under 1 s just flashes. |
| 1–10 s, or unknown total | Static label at once, spinner after ~1 s: `⠋ Resolving dependencies…` |
| > 10 s, known total | A count (discrete items) or a bar, plus an ETA once it is stable, padded and rounded: `Parsing 3 of 50 repositories · about 3 minutes remaining` |
| Several concurrent tasks | On a TTY, one live row per task, each with its own state. Off a TTY, whole lines through one writer, each prefixed with its unit (`[service-b] …`). Never partial or mixed lines |
| Stalled but alive | Keep one moving element (spinner, elapsed time) so it doesn't look hung |

- **Spinners**: about 5–12 fps (common presets run 7–12 fps; lazygit's 180 ms frame ≈ 5.6 fps),
  one fixed position, always with a label naming the action. Stop animating a spinner when it is
  hidden or its step finishes, so it doesn't keep forcing redraws. Under reduced motion or linear
  mode, replace it with static text that changes only when the step changes.
- **Elapsed time**: show it only after a delay (tig adds elapsed time to the title after 3 s) so
  fast operations don't flicker.
- **Logs**: hide detailed logs behind the progress display on success, keep a buffer, and print it
  when something fails (clig.dev).
- **Summary**: end with a persistent line that says what happened, then a next-step hint in the
  shape from [CLI output](cli-output.md#next-steps-and-hints):

  ```text
  ✓ 3 repositories · 41 files changed · 2 need attention
  Next: rewrite run show
  ```

```text
Running UpgradeSpringBoot_4_0 on 3 repositories                       0:42
  ✓ service-a     parsed 412 files · 17 changed
  ⠹ service-b     running recipe… 1,204 / 2,980 files
  · service-c     waiting
```

Status glyphs come from one set: see
[colour and type](colour-and-type.md#contrast-and-colour-only-meaning).

## States

Every pane (full-screen) or command (plain and inline) that shows data has more states than "has
data". Design each explicitly. For line output, specify what is printed, on which stream, and the
exit code:

| State | Show (pane) | Line output |
|---|---|---|
| Loading | Per-pane indicator in place of the content; the rest of the UI stays usable | Status line on stderr (TTY) or a start line (off a TTY); stdout stays empty until data arrives |
| Empty | Why it's empty and the next action: `No runs yet. Start one with: rewrite recipe run NAME` | stdout empty; the hint on stderr; exit 0 |
| Filtered to nothing | That a filter is active and how to clear it: `No items match "boot" · esc clears filter` | stdout empty; `no items match "boot"` on stderr; exit 0 unless a documented code says otherwise |
| Error | What failed, where, and how to retry or fix; keep stale data visible if there is any | Error on stderr ([format](cli-output.md#help-and-usage-errors)); non-zero documented exit code |
| Partial / stale | What's missing or when it was last updated: `updated 2 min ago · r refresh` | Results printed so far stay on stdout; stderr names what is missing; non-zero exit if any unit failed |
| Busy (action running) | A small fixed-position indicator (gitui: top-left spinner cell; lazygit: bottom line) | Status line on stderr, TTY only |
| Interrupted | Terminal restored, then exit ([Interrupts](#terminal-state-signals-and-resize)) | Status line erased or finished, cursor shown, one `interrupted` line on stderr; exit 130 |
| Too small | See [layout](layout.md#resize-and-degradation) | n/a: wrap or truncate to width ([CLI output](cli-output.md#width)) |

Never confuse empty with not-loaded-yet. A blank pane during loading reads as "nothing here".

## Messages and errors

- **Transient messages** (full-screen) go to one bar, levelled (info, warning, error), and clear after ~5–6 s
  (k9s flash bar: 6 s; Textual notifications: 5 s). A new message replaces the old one.
- **Modal dialogs** only for errors that need acknowledgement or a decision.
- **Retries** show progress as `n/max` (`Reconnecting [2/15]`), and recovery is announced as
  clearly as failure (k9s: "K8s connectivity OK").
- **Error text**: say what went wrong and how to fix it, with the most important part, usually the
  fix, last. Rewrite raw exceptions for humans, suggest the likely intended command ("did you
  mean"), and put stack traces behind `--debug` or a log file. The format per surface (prefix,
  capitalisation, final period) is in [CLI output](cli-output.md#help-and-usage-errors).
- **State changes are reported**: after an action, say what changed and suggest the next command
  (clig.dev).

## Flicker

Flicker comes from the terminal showing a half-drawn frame.

- **Overwrite, don't clear.** Never start a frame with a full clear (`CSI 2 J`); clear only on
  resize or `ctrl+l` (Will McGugan's first rule for Textual).
- **One write per frame.** Build the frame, diff it against the previous one, write the changed
  cells in one go (ncurses, Ratatui and most modern renderers double-buffer and diff).
- **Synchronized output** (mode 2026: `CSI ? 2026 h` … `CSI ? 2026 l`) makes the terminal paint
  whole frames. Probe with DECRQM (`CSI ? 2026 $ p`) and always send the end sequence, even on
  error paths. Some frameworks do this by default. tmux supports it only from 3.7, so expect more
  flicker inside older tmux.
- **Coalesce updates.** Merge state changes into frames at ≤ 60 fps (a common framework default).
  Progress output for simple CLIs needs only 4–20 Hz
  (Rich Live 4, Rich Progress 10, indicatif 20). Over SSH, bytes per frame dominate latency, so
  lower the rate.
- **Match redraw rate to data.** Dashboards refresh every 1–2 s (btop default 2000 ms, k9s 2 s),
  not every frame. Offer a pause key so a frame can be read (htop `Z`).
- **Batch multi-part changes** so the user never sees a half-applied update (see
  [frameworks](frameworks.md)).
- **Escape hatches**: `ctrl+l` for a full redraw, and an env var or flag to force a full repaint
  instead of diffs. Some ConPTY hosts (Windows Terminal) mishandle incremental writes.

## Terminal state, signals and resize

- **Restore everything you enable**, in reverse order, on every exit path: kitty keyboard flags
  (`CSI < u`, before leaving the alt screen), mouse, bracketed paste, focus reporting, line wrap,
  mode 2027/2048, then the alt screen (`?1049l`), then show the cursor (`?25h`), then termios. A
  forgotten mode leaves the user's shell broken. Use `?1049`, not `?47`/`?1047`, so the shell
  screen and cursor come back.
- **Crashes** (panics, uncaught exceptions) restore the terminal before the error prints, or the
  message is wiped with the alt screen. Check what your framework installs (see
  [frameworks](frameworks.md)).
- **Interrupts.** In raw mode `ctrl+c` is a key. Restore the terminal first, then slow cleanup with
  a time limit; a second `ctrl+c` skips cleanup. In a line CLI (plain and inline) `ctrl+c` arrives
  as a real `SIGINT`: erase or finish the status line, show the cursor, print a one-line
  interrupted message to stderr. To exit after an interrupt, re-raise `SIGINT` (so calling scripts
  stop too) or exit 130. Handle `SIGTERM` and `SIGHUP` with the same restore path.
- **Suspend** (`ctrl+z`, also a key in raw mode): restore modes, stop, and on `SIGCONT` re-enter
  raw and alt modes and redraw fully (ncurses' SIGTSTP handler is the reference sequence).
- **Crash-only startup.** Expect a previous run's cleanup not to have happened (stale locks,
  half-written state).
- **Resize.** Re-query the size, recompute the layout, redraw in full. In-band resize reports
  (mode 2048) beat racy `SIGWINCH` where supported, especially remotely. Handle 0×0 and tiny sizes
  without crashing.

## Sources

- clig.dev: https://clig.dev/ · GNU coding standards (user interfaces, errors): https://www.gnu.org/prep/standards/
- Heroku CLI style guide: https://devcenter.heroku.com/articles/cli-style-guide
- Nielsen response times: https://www.nngroup.com/articles/response-times-3-important-limits/
- NN/g progress indicators: https://www.nngroup.com/articles/progress-indicators/
- Textual: 7 things learned building a TUI framework: https://www.textualize.io/blog/7-things-ive-learned-building-a-modern-tui-framework ·
  inline apps: https://textual.textualize.io/how-to/style-inline-apps/ · loading indicator: https://textual.textualize.io/widgets/loading_indicator/
- Toad announcement (inline flicker): https://willmcgugan.github.io/announcing-toad/
- Ratatui rendering and Terminal: https://ratatui.rs/concepts/rendering/under-the-hood/, https://docs.rs/ratatui/latest/ratatui/struct.Terminal.html
- Synchronized output spec: https://github.com/contour-terminal/vt-extensions/blob/master/synchronized-output.md
- In-band resize (mode 2048): https://gist.github.com/rockorager/e695fb2924d36b2bcf1fff4a3704bd83
- tmux CHANGES and FAQ: https://github.com/tmux/tmux/blob/master/CHANGES, https://github.com/tmux/tmux/wiki/FAQ
- Rich progress: https://rich.readthedocs.io/en/latest/progress.html · indicatif: https://docs.rs/indicatif/
- Textual Linux driver (mode setup and teardown): https://github.com/Textualize/textual/blob/main/src/textual/drivers/linux_driver.py
- ncurses suspend handling: https://github.com/mirror/ncurses/blob/master/ncurses/tty/lib_tstp.c
- SIGINT handling (Cracauer): https://www.cons.org/cracauer/sigint.html
- k9s flash messages: https://github.com/derailed/k9s/blob/master/internal/model/flash.go · lazygit config: https://github.com/jesseduffield/lazygit/blob/master/docs/Config.md
- gitui: https://github.com/gitui-org/gitui · tig: https://jonas.github.io/tig/doc/manual.html · btop: https://github.com/aristocratos/btop
- Claude Code fullscreen notes (alt-screen trade-offs, ConPTY repaint): https://code.claude.com/docs/en/fullscreen
