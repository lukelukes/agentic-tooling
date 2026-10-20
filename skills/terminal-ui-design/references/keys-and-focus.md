# Keys, focus and discoverability

## Contents
- [Focus](#focus)
- [Key conventions](#key-conventions)
- [Legacy key limits](#legacy-key-limits)
- [Discoverability](#discoverability)
- [Mouse](#mouse)
- [Confirmation](#confirmation)
- [Sources](#sources)

## Focus

One region has focus at all times, and the user can always see which one.

- **Two cues, at least one neither colour nor bold.** Combine a colour change with border weight
  or style (light → heavy or double), a marker glyph in the title (`▶ Files`, `[Files]`), or reverse
  video on the selected row. Bold may be added but doesn't count: under `NO_COLOR` it may be all
  that's left, and some terminals render it as a brighter colour with no weight. A green **bold**
  border (lazygit's default) is colour plus bold only; add one of the cues above.
- **Keep unfocused selections visible.** Each unfocused pane keeps its selected row in a dimmer
  style (lazygit `inactiveViewSelectedLineBgColor`) so users don't lose their place when they come
  back.
- **Keep geometry stable.** Switch border style, not border presence: hidden border ↔ visible
  border of the same size.
- **Show the mode.** Modes (insert, filter, search, visual, rebase) appear as text: helix shows
  `NOR`/`INS`/`SEL` as a fixed-width label in the status line, and lazygit changes the focused
  border colour while searching. A user who doesn't know which mode they're in will type into the
  wrong thing.
- **Park the hardware cursor on focus** after every frame (rules in
  [accessibility](accessibility.md#the-hardware-cursor)).
- **Focus movement.** `tab`/`shift+tab` cycle; digits jump straight to a pane (lazygit `1`–`5`,
  with `[1]` in the title); `h`/`l` or `←`/`→` move between columns; `esc` backs out.

```text
unfocused                 focused (same size; border and ▶ survive NO_COLOR)
                          ┏━━━━━━━━━━━━━━━━━━━━┓
   Files                  ┃▶ Files             ┃   heavy border + ▶ + cyan (6) + bold title
   src/main.go            ┃> src/main.go       ┃   selected row: '>' + reverse video
   go.mod                 ┃  go.mod            ┃
                          ┗━━━━━━━━━━━━━━━━━━━━┛
```

## Key conventions

Users bring muscle memory from less, vim, readline and other TUIs. Match it, and give every vim key
an arrow or named-key twin so nobody is stranded. lazygit binds arrows, `hjkl` and `tab` together by
default; gitui defaults to arrows and ships a vim preset. Either works; arrows always do.

| Action | Keys |
|---|---|
| Move | `↑↓←→`, `k j h l` |
| Page | `PgUp`/`PgDn`, `b`/`f`, half page `ctrl+u`/`ctrl+d`; `space` in read-only viewers |
| Top / bottom | `Home`/`End`, `g`/`G` |
| Search, next, previous | `/` in text views; `n`, `N` while a search is active |
| Filter | `/` in lists (`esc` clears) |
| Open / drill in / confirm | `enter` |
| Toggle / primary action | `space` (except in read-only viewers, where it pages) |
| Next / previous focus | `tab` / `shift+tab` |
| Back one level, cancel, close | `esc` |
| Help | `?` |
| Command palette / command mode | `:` (k9s, tig) or `ctrl+p` (Textual) |
| Quit | `q` (root), `ctrl+c` (always) |
| Redraw | `ctrl+l` |

Each key has one meaning per context. `space` pages in read-only viewers (pagers, log views) and
toggles everywhere else. `/` filters in lists and searches in text views. `n` is next match while a
search is active, otherwise the context verb new.

**Quit semantics.** These are the cause of most "I lost my work" and "I can't get out" reports:

- `ctrl+c` always works. It quits, or for long work it interrupts with a message and quits on a
  second press (`Stopping… (ctrl+c again to force)`). In raw mode the terminal sends it as a key
  (byte 0x03), not as `SIGINT`, so the app has to handle it.
- `esc` backs out exactly one level (closes a modal, clears a filter, cancels input) and never
  silently quits from the root. Check widget defaults: some list widgets ship their own quit binding
  (on `esc`, `q` or another key; see [frameworks](frameworks.md)), which must be rebound or
  disabled when the list is embedded in a larger app.
- `q` quits from the root view, or closes the current view in a stack (tig: `q` closes, `Q`
  quits). Inside a text field it types `q`.
- Bare `esc` arrives late in legacy mode (see below), so don't put time-critical actions on it alone.

**Verbs by letter.** lazygit keeps one meaning per letter across panels: `d` is the destructive
verb everywhere (discard, delete, drop), `n` new (next match while searching), `e` edit, `space`
the primary apply or toggle, `enter` drill in, and uppercase is the stronger or reverse variant
(`c` commit vs `C` commit with editor). Put new global keys on punctuation or uppercase (`q` quit
is the standing exception), which leaves lowercase free for context actions. Knowledge then transfers from one panel to the next.

**Text inputs.** Support the readline set alongside arrows and Home/End: `ctrl+a`/`ctrl+e` line
start and end, `ctrl+k` kill to end, `ctrl+u` kill to start, `ctrl+w` delete word, `ctrl+p`/`ctrl+n`
history. While a field has focus, suspend single-letter globals. Open `$EDITOR` for multi-line text
instead of building a big textarea (some form libraries bind `ctrl+e` for this).

**`?` collides with backward search** in less and vim. Most TUIs use `?` for help and only `/` for
search. Choose one and document it.

## Legacy key limits

Without the kitty keyboard protocol, terminals send the same bytes for different keys, and multiplexers
strip more:

- `ctrl+i` = `tab`, `ctrl+m` = `enter`, `ctrl+[` = `esc`, and often `ctrl+h` = `backspace`. Never bind
  different actions to the two halves of a pair.
- `alt+x` arrives as `esc` followed by `x`, so bare `esc` can only be recognised after a timeout:
  ncurses `ESCDELAY` defaults to 1000 ms, readline to 500 ms, tmux `escape-time` to 10 ms since 3.5
  (500 ms before). Don't give meaning to `esc` followed quickly by a letter.
- No key-release events, no reliable repeat flag, no `shift+enter`. For newline-in-input use
  `alt+enter` or `ctrl+j`.
- F-keys are often captured by the terminal, tmux or the desktop. Give every F-key action a letter
  alias (htop: `F10`/`q`, `F3`/`/`, `F9`/`k`).
- macOS `Cmd`/`Option` and the Windows key normally don't reach the app.
- Inside tmux, modified keys (`extended-keys`) and focus events are off by default.

Treat the kitty protocol as progressive enhancement: request flag 1 (disambiguate) at start, pop it
on exit, crash and suspend, and use the extra keys only as optional extras. Every action needs a
legacy-safe binding. Detect support (query `CSI ? u` followed by `CSI c`; a device-attributes
reply without a flags reply means unsupported) before relying on it.

## Discoverability

Users shouldn't have to memorise keys (lazygit VISION.md). Use layers, cheapest first:

1. **Footer.** One row of the 3–8 most useful bindings for the focused pane, in `key action` pairs,
   then globals whose keys aren't already used, ending with `? help`. Put active-mode escape
   hatches first in a distinct style (lazygit: `abort rebase`). When it doesn't fit, truncate with
   `…` (lazygit) or offer an expand toggle (gitui `more [.]`); don't wrap
   unpredictably. Make labels reflect state: htop's `F5` reads `Tree` or `List`, and `F4` reads
   `FILTER` while a filter is active.
2. **`?` overlay.** Group bindings as current context, then global, then navigation. Make it
   filterable and let Enter run the highlighted action (lazygit), so help doubles as a command
   palette.
3. **Which-key popup.** After a prefix key, list the next keys and their descriptions (helix
   `space`, `g`, `m` menus), sized to its content and with an option to turn it off.
4. **Command palette.** Fuzzy search over every action (Textual `ctrl+p`, k9s `:`), with
   suggestions before the user types.
5. **Hotkeys in labels.** Highlight the key letter inside the label itself (btop `m`enu). The
   highlighted letter is both the hint and, with a mouse, the click target.

Keep **one binding registry** with key(s), long label, short footer label, whether it shows in the
footer, and a cheap check that returns a disabled reason. Generate the footer, the overlay and the
docs from it (lazygit generates `Keybindings_en.md` this way). Most frameworks have a binding or
action type for this (see [frameworks](frameworks.md)).

**Disabled actions** explain themselves. Pressing one shows the reason ("No file selected")
instead of doing nothing. Sources split on display: lazygit hides disabled bindings from the footer
but lists them with reasons in the overlay; gitui dims them in its bar. Default: hide from the
footer (space is scarce) and show with the reason in the overlay, so positions stay stable for
muscle memory.

```text
action   keys            footer label   in footer   enabled when         disabled reason
open     enter           open           yes         selection exists     "Nothing selected"
delete   d               delete         yes         selection exists     "Nothing selected"
filter   /               filter         yes         always
help     ?               help           yes         always
quit     q, ctrl+c       quit           yes         always
```

## Mouse

Treat the mouse as optional. Every mouse action needs a key, and a click goes to the same action as
that key (htop maps clicks on its function bar back to key events). Capturing the mouse breaks the
terminal's native text selection. Offer a way to turn it off (htop `-M`; yazi `mouse_events = []`;
an env var), document the selection modifier (`shift` in most Linux terminals and Windows Terminal,
`option` in iTerm2), and capture only the event classes you need. Motion and drag capture are the
most intrusive.

## Confirmation

Scale confirmation to severity (clig.dev):

| Severity | Example | Pattern | Bypass flag |
|---|---|---|---|
| Mild | delete a local file, reversible change | no dialog; offer undo (lazygit `z`), or nothing if the change is already reversible | none needed |
| Moderate | bulk change, remote delete, force push | y/N with **N** as default; offer a dry run | `--yes` |
| Severe | delete a whole app, cluster or repo | type the name to confirm | `--confirm=NAME` |

- Name the target and the consequence: `Force push to 'main'? This may rewrite history.` (gitui),
  not `Are you sure?`.
- In dialogs, put the default focus on **Cancel** so a stray Enter does nothing (k9s delete dialog:
  "Tab and Enter to confirm"). Put risky modifiers (force, cascade) inside the dialog with safe
  defaults.
- Show the selection before the verb acts (helix: select, then act; htop: tag with `space`, then
  kill). Destructive verbs then always act on something visible.
- For tools that act on live systems, offer a read-only mode and per-target overrides (k9s
  `--readonly`, per-context skin and read-only, so production can look different and be locked).
- An unconfirmed expert fast path belongs on a harder chord and in the docs (k9s `ctrl+k` kill vs
  `ctrl+d` delete with dialog).

## Sources

- lazygit VISION and keybindings: https://github.com/jesseduffield/lazygit/blob/master/VISION.md,
  https://github.com/jesseduffield/lazygit/blob/master/docs/keybindings/Keybindings_en.md,
  https://github.com/jesseduffield/lazygit/blob/master/pkg/gui/options_map.go
- k9s commands and delete dialog: https://k9scli.io/topics/commands/,
  https://github.com/derailed/k9s/blob/master/internal/ui/dialog/delete.go
- gitui command bar and strings: https://github.com/gitui-org/gitui
- tig manual: https://jonas.github.io/tig/doc/manual.html
- htop function bar and man page: https://github.com/htop-dev/htop
- helix: https://docs.helix-editor.com/usage.html, https://docs.helix-editor.com/editor.html
- btop: https://github.com/aristocratos/btop · yazi: https://yazi-rs.github.io/docs/configuration/yazi
- Textual FAQ and footer: https://textual.textualize.io/FAQ/, https://textual.textualize.io/widgets/footer/
- kitty keyboard protocol: https://sw.kovidgoyal.net/kitty/keyboard-protocol/
- less(1): https://www.man7.org/linux/man-pages/man1/less.1.html
- readline: https://tiswww.case.edu/php/chet/readline/rluserman.html
- ncurses ESCDELAY: https://invisible-island.net/ncurses/man/ncurses.3x.html · tmux: https://github.com/tmux/tmux/wiki/FAQ
- clig.dev: https://clig.dev/
