# Accessibility

## Contents
- [How assistive tech reads a terminal](#how-assistive-tech-reads-a-terminal)
- [The hardware cursor](#the-hardware-cursor)
- [Linear mode](#linear-mode)
- [Reduced motion](#reduced-motion)
- [Colour and contrast](#colour-and-contrast)
- [Sources](#sources)

## How assistive tech reads a terminal

"It's text, so it's accessible" is false. Google's CHI 2021 study of developers who use screen
readers found that the main problem with CLIs is that they are unstructured text. Full-screen TUIs
make it worse:

- Screen readers (NVDA, Orca, VoiceOver, Speakup) and braille displays (BRLTTY) **follow the
  hardware cursor**. A spinner or clock that moves the cursor to repaint makes them read whatever
  is under the cursor at that moment and drags the braille window around.
- **Full re-renders** on each change cause speech lag and instability (reports of multi-second echo
  delay in NVDA).
- Spatial review (Orca flat review) is a snapshot that doesn't update, so a 2D dashboard can't be
  explored reliably while it redraws.
- What works: single-column focus with a pinned cursor (menuconfig), and append-only output using
  scrolling regions (Irssi).
- No reliable way exists to detect a screen reader from a terminal app. Linear mode must be
  requested.

## The hardware cursor

- After every frame, **put the real cursor on the focused element**: the caret in an input, the
  selected row in a list. You may hide it from sighted users (`?25l`), but position it.
- **Never fake a caret** with reverse video while leaving the real cursor elsewhere. A bug report
  against one TUI described the real cursor sitting three lines below the drawn caret, and braille
  users found editing "nearly impossible".
- **End every repaint on focus.** Batch repaints of status bars, clocks and spinners and finish
  each with the cursor back on the focused element, ideally inside one synchronized frame.
  Otherwise braille users have to turn cursor tracking off and lose focus-following.
- **Write only what changed**, so echo is clean.
- Offer an option to keep the native cursor **visible** for magnifier users (macOS Zoom follows it).

## Linear mode

A linear (screen-reader) mode is a **separate rendering**, not a skin. Claude Code's screen-reader
mode and the accessible mode of Go's Huh form library show the shape:

- No redraws: each line is printed once and stays in scrollback.
- No box-drawing chrome; tables become `Header: value` lines; diffs keep `+`/`-` per line.
- Every line starts with a label: `error:`, `warning:`, `progress:`, `result:` (error format per
  surface: [cli-output](cli-output.md#help-and-usage-errors)).
- Arrow-key menus become numbered choices with a prompt naming the valid range:

  ```text
  Select a recipe:
  1. UpgradeSpringBoot_4_0
  2. UpgradeToJava21
  3. Cancel
  Enter a number 1-3:
  ```

- Confirmations are typed (`y`/`n`, or the name for severe actions; see
  [keys-and-focus](keys-and-focus.md#confirmation)); spinners become static status lines printed
  when the step changes (`progress: parsing service-b (2 of 3)`).
- The first line confirms the mode is on, and the terminal bell can signal that input is needed.

Any of these turns it on: a flag (`--accessible`), a non-empty `MYAPP_ACCESSIBLE`, a config
setting, or `TERM=dumb`. Optionally also read a generic non-empty `ACCESSIBLE` (Huh's README
uses it). `--accessible=false` turns off the automatic `TERM=dumb` trigger. GitHub CLI splits the
toggles: `GH_ACCESSIBLE_PROMPTER`, `GH_SPINNER_DISABLED`, `GH_ACCESSIBLE_COLORS`. Separate
toggles let users take only what they need.

```text
accessible = flag --accessible
          or env MYAPP_ACCESSIBLE is non-empty
          or env ACCESSIBLE is non-empty        (optional)
          or config accessible = true
          or (TERM == "dumb" and not flag --accessible=false)
```

A linear mode overlaps with good non-TTY output. If plain output is already labelled and complete,
linear mode can mostly reuse it, plus numbered prompts.

## Reduced motion

Terminals have no standard reduced-motion signal. Apps define their own: Textual
`TEXTUAL_ANIMATIONS=none|basic|full`, GitHub CLI `GH_SPINNER_DISABLED`, Claude Code
`prefersReducedMotion`. Provide one (`MYAPP_ANIMATIONS=none`, or a setting). Under it:

- spinners become static text that changes only when the step changes;
- no blinking, shimmer, scrolling marquees or animated transitions;
- progress bars may stay (they move only when progress changes), but don't animate their fill.

Turn animation off automatically when the stream is not a TTY and in linear mode.

## Colour and contrast

- Prefer the user's ANSI 16 palette for accessibility. Users with low vision or colour-vision
  deficiency tune it, and it's the only palette most of them can change (GitHub CLI's reason for
  its 4-bit palette).
- Honour `NO_COLOR`. Every state needs a non-colour cue (see [colour-and-type](colour-and-type.md)).
- Keep the UI usable at large font sizes, which means small grids: the too-small and drop-order
  design in [layout](layout.md#resize-and-degradation) is an accessibility feature.
- Everything is reachable by keyboard; mouse is optional (see [keys-and-focus](keys-and-focus.md#mouse)).

## Sources

- Accessibility of command line interfaces (Sampath et al., CHI 2021): https://research.google/pubs/accessibility-of-command-line-interfaces/
- Building a more accessible GitHub CLI: https://github.blog/engineering/user-experience/building-a-more-accessible-github-cli/
- gh environment variables: https://cli.github.com/manual/gh_help_environment
- Huh accessible mode: https://github.com/charmbracelet/huh
- Claude Code accessibility and screen-reader mode: https://code.claude.com/docs/en/accessibility.md
- Fake-cursor bug report: https://github.com/anthropics/claude-code/issues/910
- BRLTTY manual (cursor tracking): https://brltty.app/doc/Manual-BRLTTY/English/BRLTTY-4.html
- "The text-mode lie" (screen-reader user's account): https://xogium.me/the-text-mode-lie-why-modern-tuis-are-a-nightmare-for-accessibility
- Orca flat review: https://ubuntu.com/desktop/docs/en/latest/how-to/accessibility/orca/navigate-the-screen-using-the-screen-reader/
- Textual animation levels: https://github.com/Textualize/textual/blob/main/src/textual/_types.py
- WCAG 1.4.1 Use of Color: https://www.w3.org/WAI/WCAG22/Understanding/use-of-color.html · NO_COLOR: https://no-color.org/
