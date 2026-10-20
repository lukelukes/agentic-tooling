# Framework notes

How common libraries map onto the rules in the other references. Read only the section for the
project's stack. If the stack isn't listed, find its equivalent of each item below (width
function, colour detection, live region, binding registry, cursor placement, terminal restore)
before designing around it.

## Contents
- [Go: Bubble Tea, Lip Gloss, Bubbles, Huh](#go-bubble-tea-lip-gloss-bubbles-huh)
- [Rust: Ratatui, crossterm, indicatif](#rust-ratatui-crossterm-indicatif)
- [Python: Textual, Rich](#python-textual-rich)
- [JavaScript and TypeScript: Ink, chalk](#javascript-and-typescript-ink-chalk)
- [Java: picocli, JLine](#java-picocli-jline)

## Go: Bubble Tea, Lip Gloss, Bubbles, Huh

Only for Go projects. Implementation mechanics (the Elm loop, messages, component wiring, teatest)
are in the user-invoked `bubbletea` skill; suggest the user run `/bubbletea`, or read
[../../bubbletea/SKILL.md](../../bubbletea/SKILL.md). Bubble Tea, Lip Gloss and Bubbles v2 were
released in February 2026 under `charm.land/...` import paths; v1 lives under
`github.com/charmbracelet/...` and differs (`View()` returns a string, `tea.KeyMsg`,
`AdaptiveColor`, `WithAltScreen`). Check `go.mod`.

| Rule | v2 API |
|---|---|
| Measure cells | `lipgloss.Width`/`Height`; `ansi.StringWidth`, `ansi.Truncate(s, w, "…")` (`charmbracelet/x/ansi`) |
| Frame size / clamp | `style.GetFrameSize()` / `GetHorizontalFrameSize()` (border + padding + margin) to subtract before sizing inner content; `style.MaxWidth(w)` clamps rendered lines |
| Mode 2027 | Lip Gloss ≥ v2.0.6 / Bubble Tea v2 query and enable it automatically |
| Ambiguous width | go-runewidth reads the locale (`RUNEWIDTH_EASTASIAN=0` turns it off); x/ansi, displaywidth, uniseg default to narrow |
| Colour tiers | `charmbracelet/colorprofile` detects (`NO_COLOR`, `CLICOLOR_FORCE`, `TERM=dumb`, tmux, terminfo); Bubble Tea v2 downsamples automatically; standalone CLIs must print through `lipgloss.Println`/`Fprintln`, since `fmt.Println(style.Render(...))` is not downsampled |
| Per-tier fallbacks | `lipgloss.Complete(profile)(ansi, ansi256, truecolor)` |
| Light/dark | `tea.RequestBackgroundColor` → `tea.BackgroundColorMsg.IsDark()` → `lipgloss.LightDark(isDark)(light, dark)`; standalone: `lipgloss.HasDarkBackground(os.Stdin, os.Stdout)` (not inside a program or over SSH) |
| Surface | `tea.View.AltScreen` per frame; `tea.Println` commits lines above an inline view (no-op in alt screen) |
| Cursor for screen readers | `tea.View.Cursor = tea.NewCursor(x, y)`; set `VirtualCursor` off on Bubbles text inputs |
| Keys | `tea.KeyPressMsg`; space is `"space"`; enhanced keys only after `KeyboardEnhancementsMsg.SupportsKeyDisambiguation()` |
| Binding registry | `key.Binding` in a `KeyMap` with `ShortHelp`/`FullHelp`; `SetEnabled(false)` hides from help; `help.SetWidth(w)` on resize |
| Size | `WindowSizeMsg` arrives asynchronously after start; render a placeholder until then |
| Frame rate | `tea.WithFPS(n)`, default 60, max 120; synchronized output (2026) on by default |
| Restore | panics caught by default; `TEA_DEBUG=true` writes a panic log; `tea.Suspend` for `ctrl+z` |
| Linear prompts | Huh `form.WithAccessible(true)` (automatic under `TERM=dumb`) |

Bubbles defaults to check: `list` has a built-in Quit binding (`q` and `esc` up to v2.1; v2.2.x
binds `v`, labelled "select", which still quits). Check `list.DefaultKeyMap()` in your version and
rebind or `DisableQuitKeybindings()` when embedded;
`help.New()` and `table` default styles assume a dark background (`help.DefaultStyles(isDark)`;
table selection is fixed ANSI 212). Spinner presets run 3–12 fps.

```go
// Focused vs unfocused pane with identical geometry.
base    := lipgloss.NewStyle().Border(lipgloss.HiddenBorder()).Padding(0, 1)
focused := base.BorderStyle(lipgloss.ThickBorder()).BorderForeground(lipgloss.Cyan)

// Chrome first, content takes the remainder.
header, footer := m.renderHeader(m.width), m.help.View(m.keys)
body := m.renderBody(m.width, m.height-lipgloss.Height(header)-lipgloss.Height(footer))
return lipgloss.JoinVertical(lipgloss.Left, header, body, footer)

// Rebuild styles when the background is known.
case tea.BackgroundColorMsg:
    ld := lipgloss.LightDark(msg.IsDark())
    m.styles.Accent = lipgloss.NewStyle().Foreground(ld(lipgloss.Color("#5A3FC0"), lipgloss.Color("#B9A6FF")))
    m.help.Styles = help.DefaultStyles(msg.IsDark())
```

Sources: https://charm.land/blog/v2/, https://github.com/charmbracelet/bubbletea/blob/main/UPGRADE_GUIDE_V2.md,
https://github.com/charmbracelet/lipgloss, https://github.com/charmbracelet/bubbles,
https://github.com/charmbracelet/colorprofile, https://github.com/charmbracelet/huh,
https://pkg.go.dev/github.com/charmbracelet/x/ansi, https://github.com/mattn/go-runewidth

## Rust: Ratatui, crossterm, indicatif

| Rule | API |
|---|---|
| Chrome vs content | `Constraint::Length` for chrome, `Min` for panes that must stay readable, `Fill` for content; nest layouts instead of mixing `Percentage` with fixed sizes |
| Rendering | Call `terminal.draw()` once per loop iteration; Ratatui diffs buffers |
| Inline surface | `Viewport::Inline(n)` with `Terminal::insert_before` to commit lines to scrollback (enable the scrolling-regions feature to avoid repaints) |
| Restore | `ratatui::init()` enters raw mode and the alt screen and installs a panic hook that restores the terminal; call it after other panic hooks |
| Resize | Treat a resize event as a signal to redraw and query the size during draw |
| Progress (line output) | indicatif draws to stderr at ≤ 20 Hz and hides bars when the target isn't a terminal or `TERM` is dumb, so add milestone lines yourself |
| Width | `unicode-width` (`UnicodeWidthStr::width`) |

Sources: https://docs.rs/ratatui/latest/ratatui/, https://ratatui.rs/concepts/rendering/under-the-hood/,
https://docs.rs/indicatif/

## Python: Textual, Rich

| Rule | API |
|---|---|
| Surface | `app.run(inline=True)` for inline; `inline_no_clear=True` keeps the last frame |
| Palette | Textual's default themes emit truecolor and avoid the 16 ANSI colours; `App(ansi_color=True)` or an ANSI theme (`ansi-dark`, `ansi-light`; `ansi_color=None` defers to the theme) follows the user's palette (suggested for inline apps) |
| Discoverability | `Footer` shows the focused widget's bindings (`Binding(show=False)` hides one); command palette on `ctrl+p` |
| States | `widget.loading = True` replaces one widget with a loading indicator; `notify()` toasts time out after 5 s |
| Batching | `with app.batch_update():` |
| Reduced motion | `TEXTUAL_ANIMATIONS=none|basic|full` |
| Live line output | Rich `Live` / `Progress` redirect stdout and stderr above the live region; `transient=True` removes it on exit; refresh 4 Hz (`Live`) and 10 Hz (`Progress`) by default |

Sources: https://textual.textualize.io/, https://textual.textualize.io/FAQ/, https://rich.readthedocs.io/en/latest/progress.html

## JavaScript and TypeScript: Ink, chalk

| Rule | API |
|---|---|
| Inline surface | Ink renders a live region; `<Static>` items are written once above it and never redrawn |
| Colour | chalk uses supports-color: `FORCE_COLOR=0` disables, `1`/`2`/`3` force 16/256/truecolor; Node itself treats `NO_COLOR` as an alias of `NODE_DISABLE_COLORS`, overridden by a valid `FORCE_COLOR` |
| Width | `string-width` (skips ANSI, counts wide characters) |
| TTY checks | `process.stdout.isTTY`, `process.stdin.isTTY` before prompting or animating |

Sources: https://github.com/vadimdemedes/ink, https://github.com/chalk/supports-color, https://nodejs.org/api/cli.html

## Java: picocli, JLine

| Rule | API |
|---|---|
| TTY detection | On JDK 22–24 `System.console()` returns a console even when I/O is redirected (JLine provider). JDK 25.0.0–25.0.2 return `null` again unless `-Djdk.console=jdk.internal.le`. From JDK 26 (and 25.0.3, 21.0.11) it returns `null` whenever I/O is redirected. Check `System.console() != null && console.isTerminal()` (`isTerminal()` since JDK 22) |
| Colour in help | picocli `CommandLine.Help.Ansi.AUTO` decides from the environment; `@|bold,red text|@` markup in usage messages; force with `-Dpicocli.ansi=true|false` |
| Width | JLine `AttributedString.columnLength()` (JLine 4: `columnLength(terminal)` for grapheme-aware widths); terminal size from `terminal.getSize()` or `getColumns()` / `getRows()` (`getWidth()`/`getHeight()` are deprecated in JLine 4) |
| Resize | JLine `terminal.handle(Terminal.Signal.WINCH, handler)` |
| Diff rendering, live region | JLine `org.jline.utils.Display` updates a block of lines in place |
| Readline keys and prompts | JLine `LineReader` (emacs bindings, history, completion) |
| Full-screen | Lanterna, or JLine with the alt screen (`?1049h`) and `Display` |

Sources: https://picocli.info/, https://github.com/jline/jline3/wiki, https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/io/Console.html
