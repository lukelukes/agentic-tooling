# Layout in the character grid

## Contents
- [The grid](#the-grid)
- [Density](#density)
- [Pane patterns](#pane-patterns)
- [Resize and degradation](#resize-and-degradation)
- [Borders and spacing](#borders-and-spacing)
- [Glyph width](#glyph-width)
- [Sources](#sources)

## The grid

The unit is the cell, and cells are about twice as tall as they are wide. A one-row gap is
therefore visually about twice a one-column gap: use 1 row for vertical separation and 1–2 columns
for horizontal separation.

80×24 is still the default window size of many terminals and the size people fall back to in
splits, so design for it. 80 columns is also the conventional width for help text and
descriptions (the Heroku CLI style guide requires it).

Lay out from the outside in, as Textual's layout guide describes. Fix the chrome first (header,
footer, status line, sidebars of known width) with exact sizes, then give the remaining space to
content regions, which scroll. In constraint terms (Ratatui): `Length` for chrome, `Min` for panes
that must stay readable, `Fill` for content that takes what is left. Keep the sum of the `Min`
values below the smallest supported size; past that point a constraint solver returns an arbitrary
layout.

```text
rows:    header  = 1            (fixed)
         body    = H - 1 - 1    (fill; measured, not assumed: chrome can wrap)
         footer  = 1            (fixed)
columns: sidebar = clamp(W/3, 24, 40)   body = W - sidebar - 1 (gutter)
```

## Density

A TUI earns its place over a plain CLI by showing three things together: the current state, the
actions available, and what the last action changed (Jesse Duffield, "Lazygit 5 years on"). Spend
cells on those three first.

- **Master-detail.** Lists sit in a narrow column; the detail of the selected item fills the wide
  pane and updates as the cursor moves, without needing Enter (lazygit: side column ≈ ⅓ width).
- **Put scope in titles.** The pane title carries the item count, position and any active filter,
  so a filtered view can't be mistaken for the whole list: `Pods(default)[42] </nginx>` (k9s),
  `[main] … commit 1 of 61 (1%)` (tig).
- **Narrow and wide column sets.** Offer a toggle between a narrow and a wide set of columns
  (k9s `ctrl+w`) rather than defaulting to horizontal scrolling. One user-chosen metadata column
  (yazi's `linemode`) beats five fixed ones.
- **Values inside meters.** Overlay the number inside the bar: `CPU[|||||##    42.0%]` (htop). It
  saves columns, and in monochrome stacked segments differ by glyph (`|#*@`), not just by hue.
- **Numbers.** ASCII digits are always 1 cell wide, so right-align numbers to a fixed width with
  fixed decimals and a sign column. Normalise full-width digits (U+FF10–FF19, 2 cells) from user
  data before measuring.
- **Truncation.** Truncate by display width with a visible marker (`…`; tig uses `~` outside
  UTF-8). Truncate in the middle for paths and identifiers whose ends matter
  (`src/…/RunShowCommand.java`), and at the end for prose.
- **Scroll-off.** Keep a few rows of context around the cursor (yazi `scrolloff = 5`) so the
  selection never sits on the viewport edge.
- **Show the underlying commands** when a TUI wraps a CLI. lazygit's command log teaches the CLI
  and builds trust.

## Pane patterns

Pick the pattern that matches how users move between things:

| Pattern | Use when | Exemplar |
|---|---|---|
| Master-detail columns | A few related lists, each with detail | lazygit (panels 1–5, detail on the right) |
| Tabs | Separate workflows that don't need to be seen together | gitui (Status, Log, Files, Stashing, Stashes, `1`–`5`) |
| Drill-down stack | Read-mostly browsing; Enter opens a child, `q` pops | tig (`q` closes view, `Q` quits) |
| Command mode | Dozens of destinations, too many for one key each | k9s (`:pod`, `:deploy`, aliases, `[ ] -` history) |
| Miller columns | Hierarchies (files, trees) | yazi (`ratio = [1, 4, 3]`, 0 hides a pane) |
| Single focus column | Forms, wizards, anything screen-reader users must drive | menuconfig, form libraries |

Put the switch key in the label (`[1] Status`, `Status [1]`) so the layout teaches its own
navigation.

## Resize and degradation

The size may be unknown or 0×0 at first: some frameworks report size only after start, and a
synchronous query can return 0×0 without a TTY. Never render against an unknown or 0×0 size; show a
placeholder until a real size arrives. Recompute the whole
layout from the current size on every resize, and never cache derived sizes across resizes.

Give every pane a **minimum size and a share** (btop declares, for example, CPU 60×8 and process
list 44×16 as floors, each with a percentage share). When the terminal is smaller than the sum of
the minimums, remove whole panes in a stated **drop order**. Don't squash them all.

Degrade in steps, cheapest loss first. lazygit's arrangement shows the shape:

1. Shrink secondary chrome (lazygit's command log drops to 1 row below 40 rows).
2. Collapse unfocused panes to their title rows, an accordion where the focused pane takes the
   rest (lazygit below ~28 rows: unfocused side panels become 1 row, or 3 if height ≥ 21).
3. Change orientation when the shape changes: stack panes vertically when tall and narrow
   (lazygit portrait mode: width ≤ 84 and height ≥ 46). tig chooses split orientation from the
   aspect ratio and never lets the smaller split go below 4 rows or columns.
4. Below the true minimum, show a too-small screen, centred, that says the current and the needed
   size: `Terminal too small: 52×14, need 60×16`. Keep `q`/`ctrl+c` working there. When the
   message itself doesn't fit, show the shortest form (`52×14 < 60×16`) clipped, never wrapped.

Also give users a **zoom** key that maximises the focused pane at any size (lazygit `+`/`_` cycle
normal → half → full; tig `O`). One key solves small terminals and long content together.

Give every widget its own drop order too: htop draws a meter's caption only if it fits, then the
value text, then the bar, and clamps all width arithmetic. htop's changelog has several crashes at
narrow widths; test at 20×5.

Write the thresholds as named constants and put a degradation table in the design:

| Size | Layout |
|---|---|
| ≥ 120×40 | three panes + command log (8 rows) |
| 80×24 | two panes, log 1 row, unfocused list panels collapsed to titles |
| 60×16 | focused pane only + footer; others reachable by `1`–`5` |
| < 60×16 | too-small screen |

```text
120×40                                          80×24                          < 60×16
╭─[1] Runs──────╮╭─Detail──────────────────╮   ╭─[1] Runs─╮╭─Detail───────╮
│> 2026-10-18 … ││ Recipe: UpgradeBoot4    │   │> 10-18 … ││ UpgradeBoot4 │    Terminal too small
│  2026-10-17 … ││ 3 repos · 41 files      │   ├─[2] Repos┤│ 41 files     │      52×14, need 60×16
╰───────────────╯│                         │   ├─[3] Items┤│              │
╭─[2] Repos─────╮│                         │   │          ││              │      q quit
│  service-a    ││                         │   ╰──────────╯╰──────────────╯
╰───────────────╯╰─────────────────────────╯   ↑↓ move · enter open · ? help
↑↓ move · enter open · / filter · ? help · q quit
```

## Borders and spacing

A border costs 2 columns and 2 rows per pane. On small terminals that is often the difference
between fitting and not, so consider gutters (one blank column) and a title row instead of full
boxes, and use borders mainly to show focus or grouping.

- **Keep geometry stable across focus.** Give unfocused panes a hidden border (spaces of the same
  size) and the focused pane a visible or heavier one, so focus changes don't shift content by a
  cell.
- **Subtract the frame** (border + padding + margin) from the allotted size before sizing inner
  content, and clamp each rendered line to the inner width so overflow can't wrap and break the
  layout (see [frameworks](frameworks.md) for your library's frame-size and max-width helpers).
- **Box sets.** Light `─│┌┐└┘`, rounded `╭╮╰╯`, heavy `━┃┏┓`, double `═║╔╗`. Use light or rounded for
  ordinary panes and heavy or double to emphasise focus. Shared edges between adjacent panes
  (`├ ┤ ┬ ┴ ┼`) save a column over two separate boxes.
- **ASCII fallback** (`+-|`) for non-UTF-8 locales, limited fonts and
  CJK ambiguous-wide setups (see below). tig switches line graphics to ASCII outside a UTF-8 locale.
- **Graphs.** Braille (U+2800–28FF, 2×4 dots per cell, always 1 cell wide) for high-resolution
  sparklines; eighth blocks `▁▂▃▄▅▆▇█` for bars. btop offers `braille` / `block` / `tty` symbol sets
  because glyph coverage depends on the font and can't be detected; expose the choice.
- Modern terminals (Ghostty, kitty, foot and others) draw box, block and braille glyphs themselves,
  so they join without gaps whatever the font. Symbols for Legacy Computing (sextants, U+1FB00+)
  still depend on the font in many terminals.
- Several terminals (kitty, Ghostty, iTerm2, Windows Terminal) can enforce a minimum contrast by
  changing the foreground. That breaks half-block art built from same-colour foreground and
  background tricks; paint solid blocks with background-coloured spaces instead.

## Glyph width

Terminals, multiplexers and width libraries disagree about how many cells some text takes. When the
app and the terminal disagree, the cursor drifts and borders break.

- **Measure in cells.** Use a width function that skips escape sequences and counts wide
  characters (wcwidth/wcswidth and their per-language ports; see [frameworks](frameworks.md)).
  String length, byte count and code-point count are all wrong for styled or non-ASCII text.
  Truncate with a function that keeps escape sequences intact and measures the tail.
- **Edit by grapheme cluster.** Truncate, wrap, delete and move the cursor in whole clusters
  (UAX #29), never bytes or code points, or you leave stray combining marks and half flags.
- **ZWJ emoji are unsafe in layout.** In Mitchell Hashimoto's 2023 measurement, 🧑‍🌾 took 2 cells in
  Ghostty, foot, WezTerm and iTerm2; 4 in Alacritty, VTE, kitty, tmux and xterm; 5 in Windows
  Terminal; and 6 in Terminal.app (kitty has segmented graphemes since 0.42, so results change
  between versions; the disagreement is the point). Keep ZWJ sequences, flags, skin tones and VS16 out of borders,
  table cells, fixed columns and status bars. If you need emoji, use single-codepoint
  `Emoji_Presentation` emoji (2 cells) and make them optional.
- **VS16** (U+FE0F) can turn a 1-cell text symbol such as `✔` or `❤` into a 2-cell emoji in some
  terminals and not others. In tight layouts use the bare text symbol and count 1 cell.
- **Ambiguous width.** Most box-drawing characters, block elements, `…`, arrows `←↑→↓` and shapes
  like `▲▼●○` are East Asian Ambiguous. In CJK setups that treat ambiguous as wide they become
  2 cells and boxes break. Some width libraries switch to ambiguous-wide automatically under
  `ja`/`ko`/`zh` UTF-8 locales; others default to narrow and ignore the locale. UAX #11 says to
  treat ambiguous as narrow when the context is unknown. Keep the width library's setting
  consistent with the terminal, and ship the ASCII border fallback.
- **tmux measures width itself** (wcwidth plus partial ZWJ/emoji handling and a `codepoint-widths`
  override), so its widths can differ from a grapheme-aware outer terminal. Test inside tmux.
- **Mode 2027** (grapheme clustering) makes supporting terminals measure like UAX #29. Query it
  with DECRQM (`CSI ? 2027 $ p`), enable it with `CSI ? 2027 h` where the reply says it's
  supported, reset it on exit, and otherwise fall back to wcwidth semantics. Some frameworks do
  this for you (see [frameworks](frameworks.md)).
- **Nerd Font icons** live in the Private Use Area. Width libraries count them as 1, but the
  default Nerd Font variant draws them double-width (spilling into the next cell), "Mono" draws
  them single-width, and kitty shrinks them unless a space follows. Make icons opt-in (lazygit:
  `nerdFontsVersion: ""` by default), always follow an icon with a space and count icon + space as
  2 cells, and use only `nf-md-*` (U+F0001+) codepoints, since the old `nf-mdi-*` range was removed
  in Nerd Fonts 3.
- **Measuring at runtime.** For a chosen icon set or user-supplied glyphs, print the glyph and ask
  where the cursor ended up (`CSI 6 n` → `CSI row;col R`).
- **Right-to-left text.** A full-screen TUI positions cells itself, which is incompatible with a
  terminal's implicit BiDi reordering. Expect RTL runs to show reversed unless you reorder them
  yourself (UAX #9), and never let a terminal reorder a table row.

## Sources

- Textual, design a layout: https://textual.textualize.io/how-to/design-a-layout/
- Ratatui constraints: https://docs.rs/ratatui/latest/ratatui/layout/enum.Constraint.html
- Lazygit 5 years on: https://jesseduffield.com/Lazygit-5-Years-On/
- lazygit config and window arrangement: https://github.com/jesseduffield/lazygit/blob/master/docs/Config.md,
  https://github.com/jesseduffield/lazygit/blob/master/pkg/gui/controllers/helpers/window_arrangement_helper.go
- k9s: https://k9scli.io/topics/skins/ · tig: https://jonas.github.io/tig/doc/manual.html,
  https://jonas.github.io/tig/doc/tigrc.5.html
- htop meters and changelog: https://github.com/htop-dev/htop/blob/main/Meter.c,
  https://github.com/htop-dev/htop/blob/main/ChangeLog
- btop layout and graph symbols: https://github.com/aristocratos/btop
- yazi: https://yazi-rs.github.io/docs/configuration/yazi
- Heroku CLI style guide: https://devcenter.heroku.com/articles/cli-style-guide
- Grapheme clusters in terminals (Hashimoto): https://mitchellh.com/writing/grapheme-clusters-in-terminals
- Mode 2027 spec: https://github.com/contour-terminal/terminal-unicode-core
- UAX #11 / #29, EastAsianWidth.txt: https://www.unicode.org/reports/tr11/, https://www.unicode.org/reports/tr29/
- kitty FAQ (PUA icons): https://sw.kovidgoyal.net/kitty/faq/ · Nerd Fonts: https://github.com/ryanoasis/nerd-fonts
- Terminal BiDi recommendation: https://terminal-wg.pages.freedesktop.org/bidi/recommendation/basic-modes.html
