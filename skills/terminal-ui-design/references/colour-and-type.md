# Colour and typography substitutes

## Contents
- [Choose a strategy](#choose-a-strategy)
- [Tiers, detection and fallbacks](#tiers-detection-and-fallbacks)
- [ANSI 16 pitfalls](#ansi-16-pitfalls)
- [Light and dark backgrounds](#light-and-dark-backgrounds)
- [Turning colour off and on](#turning-colour-off-and-on)
- [Contrast and colour-only meaning](#contrast-and-colour-only-meaning)
- [Colour roles](#colour-roles)
- [Attributes as typography](#attributes-as-typography)
- [Sources](#sources)

## Choose a strategy

There are two coherent strategies. Pick one on purpose and state it in the design.

- **Follow the user's palette.** Use the 16 ANSI slots and the default foreground and background
  (SGR 39/49). The user's theme supplies the actual colours, their contrast choices and any
  transparency. bat ships an `ansi` theme that "looks decent on any terminal"; helix falls back to
  a 16-colour `base16_default` theme when truecolor isn't detected; GitHub CLI moved to the 4-bit palette for accessibility.
  This is the default for CLIs, inline UIs and anything accessibility-sensitive.
- **Own the palette.** Use truecolor with painted backgrounds for a consistent branded look.
  Textual does this deliberately, because not everyone has a well-chosen ANSI theme and ANSI
  colours can't be blended. The cost: you ignore the user's theme and transparency, you must check
  contrast yourself, and you need a separate tested 16-colour theme for weaker terminals (btop
  `--tty`, `--low-color`).

## Tiers, detection and fallbacks

| Tier | Encoding | Notes |
|---|---|---|
| Truecolor | `38;2;R;G;B` | Signals: `COLORTERM=truecolor`/`24bit`, terminfo `Tc`/`RGB`, known `TERM` |
| 256 | `38;5;N` | 16–231 are a 6×6×6 cube, 232–255 a grey ramp (fixed RGB in practice) |
| ANSI 16 | `30–37`, `90–97` | Slots 0–15 are remapped by the user's theme |
| No colour | attributes only | `NO_COLOR`, `TERM=dumb` |
| Not a TTY (and not forced) | nothing | strip all escape sequences; forcing rules are in [Turning colour off and on](#turning-colour-off-and-on) |

- A missing `COLORTERM` means "unknown", not "no truecolor": ssh and sudo strip it unless
  forwarded. When unsure, use 256. macOS Terminal.app before macOS 26 is limited to 256.
- Inside tmux/screen, assume 256 unless tmux reports `Tc`/`RGB`, and tell users how to enable it
  (`set -as terminal-features ',xterm-256color:RGB'`, tmux 3.2+).
- Let a library do detection and downsampling where one exists (see
  [frameworks](frameworks.md)), and check that the path you print through actually applies it:
  some libraries only downsample when output goes through their own writer. Detect against the
  stream you actually write to (stderr if the UI draws there).
- **Hand-pick fallbacks for key roles.** Automatic conversion collapses dark tints (the cube has
  little resolution in dark colours), and its 16-colour mapping guesses RGB values that the
  user's theme overrides anyway. For accent, selection and status colours, give an explicit value
  per tier (truecolor, 256, ANSI 16).

## ANSI 16 pitfalls

- Blue (4) text on a dark default background is hard to read; yellow and bright-yellow (3/11) text
  on a light background is nearly invisible (Julia Evans, 2024). For small text prefer red, green,
  cyan and magenta, which most themes tune for legibility.
- "Bright" slots aren't reliably bright or even coloured. Solarized puts its greys in most bright
  slots (8, 10, 11, 12, 14, 15) and orange/violet in 9 and 13. Bright-black is base03, the **dark
  background** colour in Solarized Dark. Never use bright-black as "muted grey" on the assumption
  it's grey, and never encode meaning in normal vs bright. Use the faint attribute or the default
  colour for muted text instead.
- Test with Solarized Dark, Solarized Light and one base16 theme at least.

## Light and dark backgrounds

A palette chosen for dark backgrounds often fails on light ones (and the reverse). Following the
user's palette avoids most of this. If you own the palette, define every colour as a light/dark
pair and pick at runtime.

Detection order: explicit flag or config → mode 2031 / `CSI ? 996 n` (Contour, Ghostty, kitty,
VTE, tmux 3.6+) → OSC 11 background query, classifying luminance < 0.5 as dark → `COLORFGBG`
(rxvt, Konsole) → assume dark (lazygit's default). Detection fails over ssh, su and some
terminals, so always offer a manual `--theme=light|dark` or config key. Users' terminals can switch
theme while the app runs (OS theme flip), so listen for changes instead of detecting once.

```text
query:  ESC ] 11 ; ? BEL   then   ESC [ 5 n      (DSR as a sentinel every terminal answers)
reply:  ESC ] 11 ; rgb:1e1e/1e1e/2e2e BEL   ESC [ 0 n      (terminator mirrors the query; accept BEL or ST)
        luminance 0.299R + 0.587G + 0.114B < 0.5  →  dark
        sentinel arrives first  →  unsupported; use the next rule in the order above
```

Over SSH the query must go through the client's terminal, not the server's environment.

## Turning colour off and on

Decide **per output stream**, in this order (the first rule that applies wins):

1. `--color=always|never` or `--no-color` flag, or a config setting.
2. An app-specific variable (`MYAPP_NO_COLOR`), if you offer one.
3. `NO_COLOR` present and **non-empty**, whatever its value: no colour. Empty means unset.
4. `CLICOLOR_FORCE` or `FORCE_COLOR` non-empty: colour even when piped. bixense now marks CLICOLOR
   deprecated and treats `FORCE_COLOR` as its alias, below `NO_COLOR` (this order). force-color.org
   instead lets `FORCE_COLOR` override `NO_COLOR`. State which you follow.
5. `TERM=dumb`, or the stream is not a TTY: no colour.
6. Otherwise colour (`CLICOLOR=1` means exactly this).

`NO_COLOR` covers only colour. Keep bold, reverse and underline, which is one more reason focus and
state must not rely on colour.

`FORCE_COLOR` has no single meaning. force-color.org says any non-empty value forces colour on
(even `0`); Node and supports-color read it as a level, where `0` disables and `1`/`2`/`3` mean
16/256/truecolor. If you support it, treat `0` as off (the less surprising reading) and say which
reading you use in `--help`.

## Contrast and colour-only meaning

- **Contrast.** Terminal text is never "large text" in WCAG terms, so aim for **4.5:1** for all
  readable text against the background it actually sits on. If you emit an RGB foreground, paint
  the background too, or you're measuring against an unknown colour. With pure ANSI 16 on default
  colours, contrast is the theme author's job (WCAG's user-agent clause). As a second check, APCA
  suggests |Lc| ≈ 75 for body text, 60 for secondary, 30 for disabled, 15 for dividers; WCAG 2
  overrates dark-on-dark pairs.
- **Canvas.** Under follow-the-palette, leave the main area on the default background (SGR 49) so
  transparent and themed terminals look right, and paint backgrounds only for bounded elements
  (status bar, selection, popups). Under own-the-palette, paint the canvas and ship a tested
  16-colour theme. Whenever you paint a background, set the foreground explicitly too.
- **Never colour alone** (WCAG 1.4.1). Pair every colour meaning with a glyph, word, attribute or
  position. This is the status glyph set; other references link here:

  ```text
  status:  ✓ ok    ✗ failed    ! warning    ⠋ or … running    · waiting    ⊘ skipped
  ASCII:   ok      FAIL        warn         run               wait         skip
  diff:    + added line    - removed line          (ASCII on every tier)
  rows:    > selected row (plus reverse)
  ```

  Red vs green is the most common colour-vision confusion; it needs symbols, and optionally a
  blue/orange preset (GitHub ships protan/deutan and tritan themes). Avoid dim red for critical
  errors, since protan viewers see red darker still.
- Some terminals enforce minimum contrast themselves (kitty `text_fg_override_threshold`, Ghostty
  `minimum-contrast`, iTerm2 Minimum Contrast, Windows Terminal `adjustIndistinguishableColors`).
  They shift the **foreground**, so deliberately low-contrast hints may change, and tricks with
  same-colour foreground and background break.

## Colour roles

Name colours by meaning, not by widget (k9s skins use `focusColor`, `errorColor`, `newColor`;
Textual has `$accent`, `$error`, `$text-muted`). Produce a table like this in the design:

| Role | ANSI 16 | Attributes | Non-colour cue | Truecolor light / dark |
|---|---|---|---|---|
| Focus border | cyan (6) | bold | heavy border, `▶` in title | `#0B7285` / `#66D9E8` |
| Selected row | default | reverse | `>` marker | n/a |
| Error | red (1) | bold | `✗` / `error:` | `#C92A2A` / `#FF8787` |
| Warning | yellow (3) on dark; bold default on light | — | `!` | … |
| Success | green (2) | — | `✓` | … |
| Muted / secondary (paths, ids, timings) | default | faint | position, parentheses | … |
| Key hint | default | bold key, plain label | `key action` order | … |
| Group header (CLI) | default | bold | header line, indented items below | n/a |
| Added / removed line (CLI) | green (2) / red (1) | — | `+` / `-` prefix | … |
| Next-step hint (CLI) | default | — | `Next:` prefix | n/a |

Use few colours: an accent, the status colours, and dim/bold for hierarchy. The Heroku style guide
reserves red and yellow for errors and warnings. Use red sparingly, since the eye goes straight to
it (clig.dev).

## Attributes as typography

A terminal has one size and one face, so attributes do the work of type hierarchy. Their support
varies:

| Attribute | SGR | Reliability | Use for |
|---|---|---|---|
| Bold | 1 | Universal, but may render as a **bright colour without weight** (Windows Terminal default `intenseTextStyle: bright`; Konsole brightens named colours) or as weight only (Alacritty, VTE ≥ 0.56) | headers, keys; for focus only beside a cue that is neither colour nor bold |
| Faint / dim | 2 | Inconsistent; lowers contrast | secondary text, never alone for state |
| Italic | 3 | Depends on terminal, font and terminfo; some setups (e.g. old `screen` entries in tmux) show reverse or nothing | optional flavour only |
| Underline | 4 | Wide; styled underlines (curly, dotted) need support | links, accelerators |
| Reverse | 7 | Universal, theme-adaptive, survives `NO_COLOR` and 16 colours | selection, cursor rows, status bars |
| Strikethrough | 9 | Patchy | optional, paired with a word ("done") |
| Blink | 5 | Avoid | motion; conflicts with reduced motion |

- Don't use bold to mean a different colour. If you need the bright slot, emit `90–97` explicitly.
- Reverse is the most robust selection style. If you draw selection with an explicit background
  instead, set the foreground too and check contrast. Don't reverse cells that already have custom
  colours, since the result depends on both.
- Hierarchy without colour: case and position (`SECTION`), spacing, bold, and separators
  (`──`, `·`, `│`).

## Sources

- xterm control sequences (SGR, OSC 4/10/11): https://invisible-island.net/xterm/ctlseqs/ctlseqs.html
- 256-colour layout: https://sources.debian.org/src/xterm/312-2/256colres.pl/
- Terminal colours (Julia Evans): https://jvns.ca/blog/2024/10/01/terminal-colours/
- Solarized palette: https://github.com/altercation/solarized
- bat themes: https://github.com/sharkdp/bat · Textual FAQ: https://textual.textualize.io/FAQ/
- termstandard colours (COLORTERM, DECRQSS probing): https://github.com/termstandard/colors
- Neovim background detection: https://github.com/neovim/neovim/blob/master/runtime/lua/vim/_core/defaults.lua
- Mode 2031 dark/light notifications: https://contour-terminal.org/vt-extensions/color-palette-update-notifications/
- termbg (COLORFGBG fallback): https://github.com/dalance/termbg · tmux CHANGES: https://github.com/tmux/tmux/blob/master/CHANGES
- NO_COLOR: https://no-color.org/ · CLICOLOR (deprecated): https://bixense.com/clicolors/ · FORCE_COLOR: https://force-color.org/,
  https://nodejs.org/api/cli.html
- WCAG 1.4.3 and 1.4.1: https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html,
  https://www.w3.org/WAI/WCAG22/Understanding/use-of-color.html
- APCA: https://git.apcacontrast.com/documentation/APCA_in_a_Nutshell.html
- Colour-vision deficiency (NEI): https://www.nei.nih.gov/learn-about-eye-health/eye-conditions-and-diseases/color-blindness/types-color-vision-deficiency
- Windows Terminal appearance (intenseTextStyle): https://learn.microsoft.com/en-us/windows/terminal/customize-settings/profile-appearance
- kitty config (contrast, selection): https://sw.kovidgoyal.net/kitty/conf/ · Alacritty: https://alacritty.org/config-alacritty.html
- lazygit theme config: https://github.com/jesseduffield/lazygit/blob/master/docs/Config.md · k9s skins: https://k9scli.io/topics/skins/
- Heroku CLI style guide: https://devcenter.heroku.com/articles/cli-style-guide · clig.dev: https://clig.dev/
