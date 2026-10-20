# Sources checklist

[clig.dev](https://clig.dev/) (Command Line Interface Guidelines) is the authority, and every item
from it is listed here. When sources disagree, follow clig.dev. Where it is silent, use, in order:
the Heroku CLI style guide and 12 Factor CLI Apps; POSIX Utility Syntax Guidelines and GNU Coding
Standards for argument syntax; the GitHub CLI Primer guidelines. Later sources list only what
clig.dev does not already say. Each item has a stable id, the rule, and a test. `[auto]` means a
safe black-box probe can decide it, and [`scripts/probe-cli.sh`](../scripts/probe-cli.sh) reports
it by id. In a design or review, record the id with each pass/fail, so every finding traces to a
source. `cmd` is the tool under test and `sub` any subcommand; run probes with a timeout and only
on read-only commands. All rules are paraphrased (clig.dev is CC BY-SA 4.0); sources were read on
2026-10-18.

## Contents
- [clig.dev](#cligdev)
  - [Philosophy (PHIL)](#philosophy-phil) · [The Basics (BAS)](#the-basics-bas) · [Help (HELP)](#help-help)
    · [Documentation (DOC)](#documentation-doc) · [Output (OUT)](#output-out) · [Errors (ERR)](#errors-err)
    · [Arguments and flags (ARG)](#arguments-and-flags-arg) · [Interactivity (INT)](#interactivity-int)
    · [Subcommands (SUB)](#subcommands-sub) · [Robustness (ROB)](#robustness-rob)
    · [Future-proofing (FUT)](#future-proofing-fut) · [Signals (SIG)](#signals-sig)
    · [Configuration (CFG)](#configuration-cfg) · [Environment variables (ENV)](#environment-variables-env)
    · [Naming (NAME)](#naming-name) · [Distribution (DIST)](#distribution-dist) · [Analytics (ANLY)](#analytics-anly)
- [Heroku CLI style guide (HRK)](#heroku-cli-style-guide-hrk)
- [12 Factor CLI Apps (12F)](#12-factor-cli-apps-12f)
- [POSIX Utility Syntax Guidelines (POSIX)](#posix-utility-syntax-guidelines-posix)
- [GNU Coding Standards (GNU)](#gnu-coding-standards-gnu)
- [GitHub CLI Primer (GHP)](#github-cli-primer-ghp)
- [Conflicts](#conflicts)
- [Maps to SKILL.md checklist](#maps-to-skillmd-checklist)

## clig.dev

Ids are `CLIG-<SEC>-NN`, numbered in source order within each section.

### Philosophy (PHIL)

[clig.dev#philosophy](https://clig.dev/#philosophy). Anchors: 01 `#simple-parts-that-work-together`,
02 `#consistency-across-programs`, 03 `#saying-just-enough`, 04 `#ease-of-discovery`,
05 `#robustness-principle`, 06 `#conversation-as-the-norm`. PHIL-06 was added after 01-05, so it is out
of source order; the ids stay stable. Only these subsections became items: "Human-first design" is
covered by CLIG-OUT-01, and "Empathy" and "Chaos" state attitudes with no testable rule.

- [ ] **CLIG-PHIL-01** Be a composable part: plain text in and out, honour stdin/stdout/stderr, exit codes and signals — test: `echo x | cmd ... | cat` does not hang, emits no escapes and returns the right exit code. [auto]
- [ ] **CLIG-PHIL-02** Follow terminal conventions unless deviating clearly helps — test: `-h`/`--help`, `--version`, `--` ends options, `-` is stdin, combined short flags all behave as standard. [auto]
- [ ] **CLIG-PHIL-03** Say just enough: not silent for long stretches, no debug noise — test: measure help and error volume; watch long operations for silence.
- [ ] **CLIG-PHIL-04** Make functionality discoverable from inside the tool — test: walk the tree from `cmd --help` alone; every command is reachable and described. [auto]
- [ ] **CLIG-PHIL-05** Handle unexpected input gracefully — test: empty strings, unknown and repeated flags give clean errors, no tracebacks. [auto]
- [ ] **CLIG-PHIL-06** Treat use as a conversation: suggest corrections for invalid input, make the intermediate state clear in multi-step workflows, and confirm before scary actions — test: walk a multi-step task (setup, then use; stage, then commit); each step says where the user is and what comes next; a typo gets a suggestion (CLIG-HELP-10); destructive steps confirm (CLIG-ARG-10).

### The Basics (BAS)

[clig.dev#the-basics](https://clig.dev/#the-basics)

- [ ] **CLIG-BAS-01** Parse arguments with an established library — test: source or dependencies use a known parser; `--flag=value`, `-ab` and `--` behave as standard.
- [ ] **CLIG-BAS-02** Exit 0 on success, non-zero on failure; map distinct non-zero codes to the main failure modes — test: `cmd --help` and `cmd --version` exit 0; `cmd --definitely-not-a-flag` exits non-zero; compare the exit code of a usage error with that of a runtime error (e.g. a missing file); they differ where the tool documents codes (runtime error by hand). [auto]
- [ ] **CLIG-BAS-03** Primary output goes to stdout — test: `cmd --help >out 2>err` and `cmd --version >out 2>err`; content is in `out`. [auto]
- [ ] **CLIG-BAS-04** Messages, logs and errors go to stderr — test: `cmd --bogus-flag >out 2>err`; error in `err`, `out` empty. [auto]

### Help (HELP)

[clig.dev#help](https://clig.dev/#help)

- [ ] **CLIG-HELP-01** Show full help when asked — test: `cmd --help`, `cmd -h`, `cmd help` (if subcommands) list usage, flags and subcommands with descriptions. [auto]
- [ ] **CLIG-HELP-02** When a command needs arguments and gets none, show concise help: a description, one or two examples, flag descriptions (unless there are many) and a pointer to `--help`. Does not apply to programs that are interactive by default (e.g. `npm init`) — test: for each bare command or group that needs arguments, `cmd </dev/null` prints brief usage and a `--help` hint; no trace, no long dump, no hang (a bare group that exits 0 with a listing is taken as not needing arguments). [auto]
- [ ] **CLIG-HELP-03** `-h` and `--help` mean full help on every command, even with other flags or args; do not overload `-h` (CLIG-ARG-06); a git-like tool also accepts `cmd help sub` — test: `cmd -h` equals `cmd --help`; `cmd sub -h` equals `cmd sub --help`; `cmd sub --some-flag --help` prints help and does not execute; `cmd help sub` exits 0 with help. [auto] (clig's own example list includes bare `cmd`; see [Conflicts](#conflicts))
- [ ] **CLIG-HELP-04** Top-level help gives a support path — test: `cmd --help` contains a URL or an issues/support/feedback mention. [auto]
- [ ] **CLIG-HELP-05** Help links to web docs, ideally per subcommand — test: `cmd --help` and `cmd sub --help` contain `https://` doc links. [auto]
- [ ] **CLIG-HELP-06** Lead help with examples — test: an EXAMPLES section or example invocations near the top of `cmd --help` and subcommand help. [auto]
- [ ] **CLIG-HELP-07** Many examples go to a cheat-sheet command or web page — test: judge whether examples overwhelm help; look for an examples command or link.
- [ ] **CLIG-HELP-08** List the most common flags and commands first — test: review help order against typical use.
- [ ] **CLIG-HELP-09** Format help for scanning (e.g. bold headings), degrading cleanly off a TTY — test: headings on a TTY; `cmd --help | cat` contains no `\x1b`. [auto]
- [ ] **CLIG-HELP-10** On a guessable mistake, suggest the likely correction. Never run it silently. Asking to confirm (`Did you mean ps? [y/n]`) is fine. If you auto-correct, do it on purpose and document both syntaxes — test: `cmd <subcommand minus one letter>` prints a "did you mean" and exits non-zero without running anything; on a TTY a y/n confirmation prompt also passes. [auto]
- [ ] **CLIG-HELP-11** Expecting piped stdin but stdin is a terminal: show help and exit, or print a message to stderr, but do not hang — test: `script -qc 'timeout 3 cmd' /dev/null` on a stdin-reading command returns quickly with help or a stderr hint. [auto]

### Documentation (DOC)

[clig.dev#documentation](https://clig.dev/#documentation)

- [ ] **CLIG-DOC-01** Publish docs on the web — test: a docs URL in help or README loads.
- [ ] **CLIG-DOC-02** Docs in the terminal, matching the installed version — test: `cmd help <topic>`, deep `cmd sub --help`, or man/info pages exist after install. [auto]
- [ ] **CLIG-DOC-03** Consider man pages; `cmd help sub` reaches the same content — test: `man cmd` (exit status, content) and `cmd help sub`. [auto]

### Output (OUT)

[clig.dev#output](https://clig.dev/#output)

- [ ] **CLIG-OUT-01** Humans first; use TTY detection to know when a human reads — test: compare TTY and piped output for readability.
- [ ] **CLIG-OUT-02** Machine-readable (line-oriented, greppable) output where it costs no usability — test: pipe list output to `wc -l`, `grep`, `cut`; one record per line, no decoration.
- [ ] **CLIG-OUT-03** If human output breaks line parsing, offer `--plain` — test: `--plain` (or equivalent) in help of commands with tabular or wrapped output. [auto]
- [ ] **CLIG-OUT-04** Support `--json` — test: `--json` in help; where safe, `cmd <read-only> --json | jq .` succeeds. [auto]
- [ ] **CLIG-OUT-05** On success print something brief; `-q`/`--quiet` suppresses non-essential output — test: `-q`/`--quiet` in help; check output length of a read-only command.
- [ ] **CLIG-OUT-06** When state changes, say what changed — test: in a sandbox, a state-changing command describes the change.
- [ ] **CLIG-OUT-07** Make current state easy to see — test: a status/show/list command exists.
- [ ] **CLIG-OUT-08** Suggest the next commands in a workflow — test: init/status output carries follow-up hints.
- [ ] **CLIG-OUT-09** Make boundary-crossing actions explicit (files the user didn't pass, remote servers), except internal state such as caches — test: sandbox with strace or network monitor, or design review; ignore writes to the tool's own cache or state directories.
- [ ] **CLIG-OUT-10** Increase information density with compact, scannable encodings (e.g. `ls -l` permissions) that users can learn over time — test: design review of representative output.
- [ ] **CLIG-OUT-11** Use colour with intention, not everywhere — test: design review of TTY output.
- [ ] **CLIG-OUT-12** Decide colour per stream: no colour on a stream that is not a TTY (stderr may stay coloured when only stdout is piped), and none when `NO_COLOR` is non-empty, `TERM=dumb` or `--no-color` is passed; an app-specific `MYAPP_NO_COLOR` is optional — test: `cmd --help | cat`; under a pty `NO_COLOR=1 cmd --help` and `TERM=dumb cmd --help`; none contain `\x1b[`; under a pty `cmd --bogus | cat` keeps stderr colour if `cmd --bogus` colours it. [auto]
- [ ] **CLIG-OUT-13** No spinners, bars or animation when stdout is not a TTY — test: redirect a long-ish safe command to a file; no `\r` or cursor escapes. [auto]
- [ ] **CLIG-OUT-14** Symbols and emoji only where they add clarity — test: design review.
- [ ] **CLIG-OUT-15** No developer-only detail by default; keep it behind verbose — test: default and error output hold no internal ids, debug lines or traces; `-v`/`--verbose` or `--debug` exists; get usability feedback from outsiders and newcomers to find such output.
- [ ] **CLIG-OUT-16** No log-style noise on stderr by default — test: `cmd --bogus 2>err` and a safe command; `err` has no INFO/DEBUG/TRACE level prefixes or timestamps (a plain `error:` message is fine; a bracketed `[ERROR]` is worth a look). [auto]
- [ ] **CLIG-OUT-17** Page long output (e.g. `less -FIRX`), but only when stdin or stdout is a TTY ("or" is clig's literal wording; checking stdout is the practical test) — test: under a pty, output longer than the screen is paged (and `PAGER` is honoured); piped, it never starts a pager (no hang under timeout).

### Errors (ERR)

[clig.dev#errors](https://clig.dev/#errors)

- [ ] **CLIG-ERR-01** Catch expected errors and rewrite them for humans, with a fix — test: a missing file argument and an invalid flag value give a plain message with a hint, no raw exception. [auto]
- [ ] **CLIG-ERR-02** Keep errors concise; group repeats under one header — test: line count of error output; no duplicated lines.
- [ ] **CLIG-ERR-03** Put the key information where the eye lands (usually the end); colour sparingly — test: last lines of error output hold the key message.
- [ ] **CLIG-ERR-04** Unexpected errors give debug info and how to report the bug, possibly in a file — test: review the crash handler.
- [ ] **CLIG-ERR-05** Make bug reports effortless (e.g. a pre-filled issue URL) — test: crash output or help has a bug-report link.

### Arguments and flags (ARG)

[clig.dev#arguments-and-flags](https://clig.dev/#arguments-and-flags)

- [ ] **CLIG-ARG-01** Prefer flags to positional arguments — test: count positionals per usage line.
- [ ] **CLIG-ARG-02** Every flag has a long form — test: in `cmd --help` and every `cmd sub --help`, no option appears only as `-x`. [auto]
- [ ] **CLIG-ARG-03** Single letters only for frequent flags, especially at top level — test: judge each short flag.
- [ ] **CLIG-ARG-04** Several positionals are fine for simple actions on several files — test: file-taking usage lines accept multiple paths.
- [ ] **CLIG-ARG-05** No two or more positionals with different meanings, except for a common, primary action where the brevity is worth memorizing (e.g. `cp src dst`) — test: usage lines with more than one positional role are reported for review, never failed. [auto]
- [ ] **CLIG-ARG-06** Use standard flag names (`-a/--all`, `-d/--debug`, `-f/--force`, `--json`, `-h/--help`, `-n/--dry-run`, `--no-input`, `-o/--output`, `-p/--port`, `-q/--quiet`, `-u/--user`, `--version`, `-v`) — test: compare help flags with the list; flag mismatches such as `-h` not meaning help. [auto]
- [ ] **CLIG-ARG-07** Defaults are right for most users — test: design review.
- [ ] **CLIG-ARG-08** Prompt for missing input instead of failing — test: under a pty, omit a required value; it prompts.
- [ ] **CLIG-ARG-09** Never require a prompt; every prompted value has a flag or arg — test: commands with `</dev/null` under a timeout do not hang; help shows flags for prompted values. [auto]
- [ ] **CLIG-ARG-10** Confirm dangerous actions by severity (mild: optional; moderate: y/n, and offer a dry run; severe: type the name), with `-f/--force` or `--confirm=NAME` for scripts; treat implicit bulk deletion (e.g. lowering a count in config from 10 to 1) as severe — test: destructive commands document force/confirm/dry-run; in a sandbox, prompt on a TTY, refuse without the flag off a TTY.
- [ ] **CLIG-ARG-11** Where a file is read or written, `-` means stdin or stdout — test: `echo data | cmd sub -` or `cmd sub -o -` on a read-type command. [auto]
- [ ] **CLIG-ARG-12** Optional-value flags accept a word like `none` to disable — test: help or docs of such flags.
- [ ] **CLIG-ARG-13** Arguments, flags and subcommands work in any order where possible — test: `cmd --help sub`, `cmd sub --help`, `cmd --verbose sub --help` and `cmd sub --help --verbose` agree. [auto]
- [ ] **CLIG-ARG-14** No secrets as flag values; read them from a file or stdin — test: help has no `--password`/`--token`/`--secret`/`--api-key` taking a value directly (`--*-file` and `--*-stdin` are fine). [auto]

### Interactivity (INT)

[clig.dev#interactivity](https://clig.dev/#interactivity)

- [ ] **CLIG-INT-01** Prompt or show interactive UI only when stdin is a TTY; otherwise fail naming the flag — test: possibly-prompting commands with `</dev/null` under a timeout exit non-zero quickly and name the flag. [auto]
- [ ] **CLIG-INT-02** `--no-input` disables all prompts; if the command needs input, fail and tell the user which flag passes it — test: `cmd --help` lists `--no-input` or an equivalent; `cmd <prompting-cmd> --no-input </dev/null` exits non-zero quickly and names a flag (the probe runs only the safe command with it). [auto]
- [ ] **CLIG-INT-03** Hide password input — test: under a pty, typed characters are not echoed.
- [ ] **CLIG-INT-04** The user can always get out: `ctrl-c` works, any special escape is shown — test: under a pty, SIGINT at a prompt exits promptly.

### Subcommands (SUB)

[clig.dev#subcommands](https://clig.dev/#subcommands) (the source heading has no explicit id; this is the generated slug).

- [ ] **CLIG-SUB-01** Same flag names, output formats and behaviour across subcommands — test: across all subcommand help, flag one concept spelled two ways (`--output`/`--out`) or one short letter with two meanings. [auto]
- [ ] **CLIG-SUB-02** One naming scheme (e.g. noun verb) and one verb set across levels — test: enumerate the tree; word order and verbs (create/list/delete) are consistent. [auto]
- [ ] **CLIG-SUB-03** No confusingly similar names (`update`/`upgrade`) — test: list near-synonyms and small edit-distance pairs for review. [auto]

### Robustness (ROB)

[clig.dev#robustness-guidelines](https://clig.dev/#robustness-guidelines)

- [ ] **CLIG-ROB-01** Validate input early, before doing damage — test: non-numbers to numeric flags, bad enum values: immediate clear error, non-zero exit. [auto]
- [ ] **CLIG-ROB-02** Respond within ~100 ms, especially before network calls — test: time `cmd --help` and `cmd --version` (well under 1 s); time to first byte of a network command. [auto]
- [ ] **CLIG-ROB-03** Show progress for long operations — test: under a pty, a long operation shows progress.
- [ ] **CLIG-ROB-04** Parallelise thoughtfully; output stays readable, errors visible — test: review concurrent output handling.
- [ ] **CLIG-ROB-05** Network operations have configurable timeouts with sane defaults — test: sandbox, unroutable host (10.255.255.1) fails eventually; `--timeout` exists.
- [ ] **CLIG-ROB-06** A failed or interrupted run can be resumed by rerunning — test: sandbox, interrupt and rerun.
- [ ] **CLIG-ROB-07** Crash-only: no cleanup needed on exit; defer it to the next run — test: sandbox, SIGKILL mid-operation, rerun works without manual cleanup.
- [ ] **CLIG-ROB-08** Expect misuse (scripts, bad networks, many instances, odd environments) — test: empty args, long strings, Unicode, missing HOME, read-only dirs, parallel runs.

### Future-proofing (FUT)

[clig.dev#future-proofing](https://clig.dev/#future-proofing)

- [ ] **CLIG-FUT-01** Prefer additive changes (new flags) — test: diff interface across versions for removed or renamed flags.
- [ ] **CLIG-FUT-02** Warn in the program before a breaking change, with a migration path; stop warning once the user has migrated — test: deprecated flags print a warning; the new form prints none; changelog.
- [ ] **CLIG-FUT-03** Human output may change; machine output (`--json`, `--plain`) stays stable — test: stability documented; diff across versions.
- [ ] **CLIG-FUT-04** No catch-all default subcommand — test: `cmd some-unknown-word` gives an unknown-command error and non-zero exit, and runs nothing. [auto]
- [ ] **CLIG-FUT-05** No arbitrary prefix abbreviations; only explicit, stable aliases — test: `cmd <prefix> --help` (e.g. `cmd ins` for `install`) is rejected unless a documented alias. [auto]
- [ ] **CLIG-FUT-06** Avoid dependencies on external services that may vanish — test: review hardcoded URLs and services; `--help`/`--version` work offline.

### Signals (SIG)

[clig.dev#signals](https://clig.dev/#signals)

- [ ] **CLIG-SIG-01** On `ctrl-c` say so immediately and exit quickly; bound cleanup with a timeout — test: SIGINT a long safe command; fast exit. Exit status 130 (128+SIGINT) is a shell convention from outside clig.dev; the probe warns on other codes. [auto]
- [ ] **CLIG-SIG-02** On the first `ctrl-c`, say what a second one will do (it may be destructive, e.g. Docker Compose's "press Ctrl+C again to force"); a second `ctrl-c` skips slow cleanup — test: after the first SIGINT the output has the hint; a second SIGINT during cleanup exits at once.

### Configuration (CFG)

[clig.dev#configuration](https://clig.dev/#configuration)

- [ ] **CLIG-CFG-01** Per-invocation settings (debug level, dry run) are flags — test: help has `--verbose`, `--dry-run`, not config-only.
- [ ] **CLIG-CFG-02** Mostly-stable settings (per machine or session) are flags and usually env vars — test: docs name env equivalents.
- [ ] **CLIG-CFG-03** Project settings live in a command-specific, version-controlled file — test: docs name a project config file.
- [ ] **CLIG-CFG-04** User config follows XDG (`$XDG_CONFIG_HOME`, `~/.config`) — test: scratch `HOME` and `XDG_CONFIG_HOME`; files appear under XDG paths, not `~/.cmd`. [auto]
- [ ] **CLIG-CFG-05** Ask before modifying other programs' config, say what changes, prefer new files to edits; when appending to or modifying a system-wide config file, mark the additions with a dated comment — test: sandbox `HOME`, run setup, diff dotfiles, check for a prompt; each added block in the diff is wrapped in a dated comment.
- [ ] **CLIG-CFG-06** Precedence, highest first: flags, env, project config, user config, system config — test: set one option three ways in a sandbox; flag beats env beats config.

### Environment variables (ENV)

[clig.dev#environment-variables](https://clig.dev/#environment-variables)

- [ ] **CLIG-ENV-01** Use env vars for behaviour that depends on context — test: design review.
- [ ] **CLIG-ENV-02** Names use only uppercase letters, digits and underscores, not starting with a digit — test: documented names match `^[A-Z_][A-Z0-9_]*$`. [auto]
- [ ] **CLIG-ENV-03** Values are single-line — test: review documented vars.
- [ ] **CLIG-ENV-04** Don't reuse widely used names for your own meaning — test: compare with POSIX standard variables; expect a tool prefix.
- [ ] **CLIG-ENV-05** Honour general-purpose vars: `NO_COLOR`, `FORCE_COLOR`, `DEBUG`, `EDITOR`, `HTTP(S)_PROXY`/`ALL_PROXY`/`NO_PROXY`, `SHELL` (only to open an interactive session; scripts use a specific interpreter such as `/bin/sh`), `TERM`/`TERMINFO`/`TERMCAP`, `HOME`, `TMPDIR`, `PAGER`, `LINES`/`COLUMNS` — test: under a pty `NO_COLOR=1` and `TERM=dumb` (no escapes); `COLUMNS=40` (help wraps); `PAGER=cat`; `TMPDIR` set to a scratch dir. [auto]
- [ ] **CLIG-ENV-06** Read a project `.env` where it makes sense — test: scratch dir with `.env` setting a tool var.
- [ ] **CLIG-ENV-07** `.env` is not a substitute for a config file — test: design review.
- [ ] **CLIG-ENV-08** No secrets from env vars; use credential files, pipes, sockets or secret managers — test: docs show no `*_TOKEN`/`*_PASSWORD`/`*_SECRET` var as the primary secret input.

### Naming (NAME)

[clig.dev#naming](https://clig.dev/#naming)

- [ ] **CLIG-NAME-01** A simple, memorable word, not too generic — test: judge; `command -v NAME` on a typical system finds no clash.
- [ ] **CLIG-NAME-02** Lowercase only, dashes only if needed — test: binary and subcommand names match `^[a-z][a-z-]*$`. [auto]
- [ ] **CLIG-NAME-03** Short, but not cryptic; names of 1 or 2 letters (`cd`, `ls`, `ps`) are for core utilities — test: judge the command name (and subcommand names); flag a very long name or a 1-2 letter name on a non-core tool.
- [ ] **CLIG-NAME-04** Easy to type — test: judge keyboard ergonomics.

### Distribution (DIST)

[clig.dev#distribution](https://clig.dev/#distribution)

- [ ] **CLIG-DIST-01** Ship a single binary where possible; otherwise use the platform's native package installer so nothing is scattered on disk. Language-specific tools (e.g. a linter) may assume their interpreter — test: inspect release artifacts and install method.
- [ ] **CLIG-DIST-02** Make uninstall easy and document it next to install — test: README or docs.

### Analytics (ANLY)

[clig.dev#analytics](https://clig.dev/#analytics)

- [ ] **CLIG-ANLY-01** No telemetry without consent; prefer opt-in (ask users). Be explicit about what you collect, why, how anonymous it is and how long you keep it. If opt-out, say so clearly and make disabling easy — test: sandbox with network blocked or traced (`unshare -n`, `strace -e connect`) during `--help`/`--version`; look for a disclosure (what, why, anonymisation, retention) and an opt-in prompt or opt-out.
- [ ] **CLIG-ANLY-02** Prefer alternatives (instrumented docs, download counts, talking to users) — test: design review.

## Heroku CLI style guide (HRK)

[devcenter.heroku.com/articles/cli-style-guide](https://devcenter.heroku.com/articles/cli-style-guide).
Ids follow source order; subsections link to their parent heading. Items the extraction marked as
duplicates were re-checked against the clig.dev source, and those clig.dev does not state are kept.

Covered by clig: HRK-01 humans first (CLIG-OUT-01), HRK-02 consistent conventions (CLIG-SUB-01),
HRK-10 stdin for streamed data (CLIG-ARG-01, CLIG-HELP-11), HRK-11 named flags over
positionals (CLIG-ARG-01, CLIG-ARG-05), HRK-14 one obvious positional (CLIG-ARG-05), HRK-15
skippable prompts (CLIG-ARG-09), HRK-17 progress on stderr (CLIG-ROB-03, CLIG-OUT-13), HRK-18
colour for scanning (CLIG-OUT-11), HRK-21 colour off (CLIG-OUT-12), HRK-22 `--json` (CLIG-OUT-04),
HRK-23 never break GA interfaces (CLIG-FUT-01, CLIG-FUT-03), HRK-24 grep-friendly rows
(CLIG-OUT-02), HRK-27 stdout/stderr (CLIG-BAS-03, CLIG-BAS-04).

### Naming the command

[#naming-the-command](https://devcenter.heroku.com/articles/cli-style-guide#naming-the-command)

- [ ] **HRK-03** Topics are plural nouns, commands are verbs — test: review the tree from root help.
- [ ] **HRK-04** Each plugin adds one topic or extends an existing one — test: review the command manifest.
- [ ] **HRK-05** Topic and command names are one lowercase word; kebab-case only when unavoidable, never `_` or camelCase — test: each name segment matches `^[a-z]+(-[a-z]+)*$`. [auto]
- [ ] **HRK-06** A bare topic lists its items; no separate `list` command — test: grep the command list for `list`; run a bare topic read-only and check it lists. [auto] (see [Conflicts](#conflicts))

### Description

[#description](https://devcenter.heroku.com/articles/cli-style-guide#description)

- [ ] **HRK-07** Every topic and command has a description — test: every command row in root and topic help has description text. [auto]
- [ ] **HRK-08** Descriptions fit in 80 columns — test: with `COLUMNS=80`, no help line exceeds 80 characters. [auto]
- [ ] **HRK-09** Descriptions start lowercase, no trailing period — test: description column: first character lowercase, last not `.`. [auto]

### Input

[#input](https://devcenter.heroku.com/articles/cli-style-guide#input)

- [ ] **HRK-12** Every flag has a short description, lowercase, no trailing period — test: each flag row in `cmd --help` has one, starting lowercase, not ending in `.`, within width. [auto]
- [ ] **HRK-13** Flags complete better than args (part of the HRK-11 rationale; implied by HRK, not stated as a rule; see 12F-03 for completion itself) — test: a completion command or script exists; report whether it offers values for typed flags. [auto]

### Output

[#output](https://devcenter.heroku.com/articles/cli-style-guide#output)

- [ ] **HRK-16** Output commands print their data to stdout — test: a read command with `2>/dev/null` still shows all data. [auto]

### Colors

[#colors](https://devcenter.heroku.com/articles/cli-style-guide#colors)

- [ ] **HRK-19** Few contrasting colours in one place; a couple of colours plus dim/bold is often enough — test: count distinct SGR colours in pty output for review (no hard threshold).
- [ ] **HRK-20** Red and yellow are typically reserved for errors and warnings — test (advisory): under a pty, note SGR 31/33/91/93 outside error or warning output for review.

### Human vs machine output

[#human-readable-output-vs-machine-readable-output](https://devcenter.heroku.com/articles/cli-style-guide#human-readable-output-vs-machine-readable-output)

- [ ] **HRK-25** Rows stay useful under grep, even when `grep --context` is needed to see sibling rows — test: `cmd list | grep -C1 X` gives meaningful output.
- [ ] **HRK-26** `--json` returns complete objects, not only the table's columns — test: JSON keys are a superset of table columns.

### Dependency guidelines

[#dependency-guidelines](https://devcenter.heroku.com/articles/cli-style-guide#dependency-guidelines)

- [ ] **HRK-28** No native or compiled dependencies that need a toolchain or break on runtime upgrades — test: manifest and lockfile have no node-gyp or native addons.
- [ ] **HRK-29** Few dependencies; prune outdated and unused ones — test: `npm ls`, `yarn outdated`, size of `node_modules`.
- [ ] **HRK-30** Dev-only tools are dev dependencies — test: review `dependencies` against `devDependencies`.
- [ ] **HRK-31** Prefer lean libraries over heavy ones — test: manifest against the guide's discouraged list.

## 12 Factor CLI Apps (12F)

[12 Factor CLI Apps](https://charlesreid1.com/wiki/12_Factor_CLI_Apps) (the original Medium post
returned 403; this is a summary mirror). Ids follow source order; section links are to the mirror.

Covered by clig: 12F-01 full help for `cli`, `--help`, `-h`, `help` (CLIG-HELP-01; bare `cli`
differs, see [Conflicts](#conflicts)), 12F-02 `sub --help` and `sub -h` (CLIG-HELP-03), 12F-04 docs
from the help source (CLIG-DOC-03), 12F-05 flags over positionals (CLIG-ARG-01), 12F-08
stdout/stderr (CLIG-BAS-03, CLIG-BAS-04), 12F-11 fancy output on a TTY (CLIG-OUT-11,
CLIG-ROB-03), 12F-12 no colour or spinners off a TTY (CLIG-OUT-12, CLIG-OUT-13), 12F-13
`TERM=dumb`/`NO_COLOR`/`--no-color`/`MYAPP_NOCOLOR` (CLIG-OUT-12), 12F-14 prompt only on a TTY
(CLIG-INT-01), 12F-15 confirm dangerous actions (CLIG-ARG-10), 12F-24 subcommands beyond one task
(clig Subcommands, intro), 12F-25 no default action when bare (CLIG-HELP-02, CLIG-FUT-04), 12F-27
XDG directories (CLIG-CFG-04).

### Rule 1: Great help is essential

[#Rule_1](https://charlesreid1.com/wiki/12_Factor_CLI_Apps#Rule_1:_Great_help_is_essential)

- [ ] **12F-03** Provide shell completion — test: help lists a `completion` command or flag; running it emits a script. [auto]

### Rule 2: Prefer flags to arguments

[#Rule_2](https://charlesreid1.com/wiki/12_Factor_CLI_Apps#Rule_2:_Prefer_flags_to_arguments)

- [ ] **12F-06** `--` ends option parsing; the rest passes through untouched — test: `cmd <harmless> -- --not-a-flag` is not rejected as an unknown flag. [auto]

### Rule 3: Make the version easy to find

[#Rule_3](https://charlesreid1.com/wiki/12_Factor_CLI_Apps#Rule_3:_Make_version_number_easy_to_find)

- [ ] **12F-07** Version via `--version` and `-V`, and a `version` subcommand on multi-command CLIs — test: each exits 0 with a version pattern on stdout. [auto]

### Rule 4: Mind stdout and stderr

[#Rule_4](https://charlesreid1.com/wiki/12_Factor_CLI_Apps#Rule_4:_Mind_stdout_and_stderr)

- [ ] **12F-09** Pass a wrapped subprocess's stderr through — test: make the wrapped tool fail; its stderr appears.

### Rule 5: Handle things going wrong

[#Rule_5](https://charlesreid1.com/wiki/12_Factor_CLI_Apps#Rule_5:_Handle_things_going_wrong)

- [ ] **12F-10** Errors carry a code, a title, a description, a fix and a URL — test: unknown flag, missing arg and bad value each name the problem and a fix on stderr; report whether a code or URL is present. [auto]

### Rule 7: Accept input from the user

[#Rule_7](https://charlesreid1.com/wiki/12_Factor_CLI_Apps#Rule_7:_Accept_input_from_user)

- [ ] **12F-16** Consider checkbox/radio selection for interactive choices — test: manual interactive review.

### Rule 8: Use tables

[#Rule_8](https://charlesreid1.com/wiki/12_Factor_CLI_Apps#Rule_8:_Use_tables)

- [ ] **12F-17** Tables have no borders (for cut, grep, awk) and fit the terminal width — test: piped list output has no box-drawing characters (`│┌─`); with `COLUMNS=60` lines fit or are truncated. [auto]
- [ ] **12F-18** A few columns by default; `--columns a,b` chooses — test: `--columns` in list help; a subset changes the header. [auto]
- [ ] **12F-19** Truncate wide rows by default; `--no-truncate` shows all — test: `--no-truncate` in help; line lengths differ with and without it. [auto]
- [ ] **12F-20** Headers by default; `--no-headers` hides them — test: `--no-headers` in help; first line is data with it. [auto]
- [ ] **12F-21** `--filter` and `--sort` on table columns — test: both in list help. [auto]

### Rule 9: Be speedy

[#Rule_9](https://charlesreid1.com/wiki/12_Factor_CLI_Apps#Rule_9:_Be_speedy)

- [ ] **12F-22** Aim for 100-500 ms; 500 ms-2 s is usable; over 2 s is languid (see CLIG-ROB-02) — test: time `cmd --help` and `cmd --version` over several runs; local policy: warn above 500 ms, fail above 2 s. [auto]

### Rule 10: Encourage contributions

[#Rule_10](https://charlesreid1.com/wiki/12_Factor_CLI_Apps#Rule_10:_Encourage_contributions)

- [ ] **12F-23** Publish a contributing guide, licence and code of conduct — test: repo has CONTRIBUTING, LICENSE, CODE_OF_CONDUCT.

### Rule 11: Be clear about subcommands

[#Rule_11](https://charlesreid1.com/wiki/12_Factor_CLI_Apps#Rule_11:_Be_clear_about_subcommands)

- [ ] **12F-26** One separator for nested topics, spaces (git) or colons (heroku), everywhere — test: all nested commands in the help tree use one separator. [auto]

## POSIX Utility Syntax Guidelines (POSIX)

[POSIX.1-2024 XBD 12.2](https://pubs.opengroup.org/onlinepubs/9799919799/basedefs/V1_chap12.html#tag_12_02).
POSIX-NN is Guideline NN.

- [ ] **POSIX-01** Utility name is 2–9 characters — test: length of the executable basename. [auto]
- [ ] **POSIX-02** Utility name uses only lowercase letters and digits — test: basename matches `^[a-z0-9]+$`. [auto] (see [Conflicts](#conflicts))
- [ ] **POSIX-03** Short options are one alphanumeric character; no multi-digit options; `-W` reserved for vendor extensions — test: review documented short options for `-foo`, `-12` or non-vendor `-W`.
- [ ] **POSIX-04** Every option starts with `-` — test: review for `+`, `/` or unprefixed (tar `xvf`, dd `key=value`) options.
- [ ] **POSIX-05** Argument-less options group behind one `-`, optionally ending with one that takes an argument (`-abo file`) — test: `-ab` equals `-a -b` for side-effect-free flags.
- [ ] **POSIX-06** Option and option-argument as separate words work (`-o value`); the attached form is an extra — test: `-o value` works on a read-only option.
- [ ] **POSIX-07** Option-arguments are not optional — test: help and docs have no `[=VALUE]` or `-n[NUM]` syntax (grepping `--help` for `[=` is a rough signal).
- [ ] **POSIX-08** Several values for one option come as one comma- or blank-separated argument — test: `a,b,c` works in one argument.
- [ ] **POSIX-09** Options precede operands on the command line — test: `cmd -x OPERAND` works (see [Conflicts](#conflicts) for operands before options).
- [ ] **POSIX-10** The first `--` that is not an option-argument ends options — test: `cmd -- --version` (or `cmd -- --help`) does not print version or help; it treats the word as an operand or gives a usage error naming it. Read-only operands only. [auto]
- [ ] **POSIX-11** Options are order-independent unless documented mutually exclusive with last-one-wins; repeated options with arguments apply in order — test: `-a -b` equals `-b -a`; `--color`/`--no-color` documented last-wins.
- [ ] **POSIX-12** Operand order may matter, but each position's meaning is documented — test: docs define positions (e.g. `SOURCE... DEST`).
- [ ] **POSIX-13** `-` as a file operand means only stdin (or stdout for an output file), or a file literally named `-`; document which — test: `printf x | cmd -` reads stdin; docs say what `-` means.
- [ ] **POSIX-14** Anything shaped like an option (or a group of them) parses as options, not operands — test: a `-x`-shaped argument is parsed or rejected as an option, never silently taken as an operand.

## GNU Coding Standards (GNU)

Ids follow source order. Some GNU items restate clig.dev ones; both ids are kept so a probe can
report either.

### 4.8 Command-Line Interfaces

[Command_002dLine-Interfaces.html](https://www.gnu.org/prep/standards/html_node/Command_002dLine-Interfaces.html)

- [ ] **GNU-01** Follow the POSIX guidelines, ideally via getopt/getopt_long or an equivalent library — test: code review; POSIX checks show the symptoms.
- [ ] **GNU-02** GNU getopt permits options anywhere, including after operands (a GNU extension, not POSIX; advisory, CLIG-ARG-13 is the rule) — test: `cmd OPERAND --flag` equals `cmd --flag OPERAND`; `cmd sub --help` against `cmd --help sub` is a safe variant.
- [ ] **GNU-03** Every single-letter option has a long name (also CLIG-ARG-02) — test: every `-x` line in `--help` also shows a `--long`. [auto]
- [ ] **GNU-04** Operands are input files; output files are named by an option (`-o`/`--output`) — test: synopsis review; no trailing positional output.
- [ ] **GNU-05** Every program supports `--version` and `--help` — test: neither is rejected as unknown. [auto]

### 4.8.1 --version

[_002d_002dversion.html](https://www.gnu.org/prep/standards/html_node/_002d_002dversion.html)

- [ ] **GNU-06** `--version` prints name, version, origin and legal status to stdout and exits 0 — test: `cmd --version >out 2>err; echo $?` gives 0, non-empty `out`, empty `err`. [auto]
- [ ] **GNU-07** After `--version`, ignore all other options and arguments — test: `cmd --version --no-such-flag bogus-operand` matches plain `--version`, exit 0. [auto]
- [ ] **GNU-08** First line is parseable, version after the last space (`prog (pkg) 1.2.3`) — test: tail of line 1 matches `^v?[0-9]+(\.[0-9]+)*`. [auto]
- [ ] **GNU-09** Program name is a fixed string, not `argv[0]` — test: run via a symlink or `exec -a othername cmd --version`; line 1 unchanged. [auto]
- [ ] **GNU-10** Programs in a larger package show `name (package[ pkgver]) version` — test: line 1 format; n/a for standalone tools. [auto]
- [ ] **GNU-11** Extra version lines only for libraries that matter for debugging, formatted like line 1 — test: judgement review.
- [ ] **GNU-12** Copyright notice(s) after the version lines, one per line; listing only the most recent year is enough; the program name may be left out — test: a `Copyright (C|©) YEAR` line after line 1. [auto]
- [ ] **GNU-13** Translations keep the word "Copyright" in English — test: `LANG=de_DE.UTF-8 cmd --version` still contains `Copyright`. [auto]
- [ ] **GNU-14** A licence line names the licence, preferably by abbreviation (e.g. GPLv3+) — test: a `License` line with an identifiable licence. [auto]
- [ ] **GNU-15** State briefly that it is free software and has no warranty as far as law permits — test: free-software and `NO WARRANTY` text (free-software projects). [auto]
- [ ] **GNU-16** Optional credit line for main authors — test: report whether `Written by` is present; never a fail.

### 4.8.2 --help

[_002d_002dhelp.html](https://www.gnu.org/prep/standards/html_node/_002d_002dhelp.html)

- [ ] **GNU-17** `--help` prints brief usage to stdout and exits 0 — test: `cmd --help >out 2>err; echo $?` gives 0, non-empty `out` (ideally starting `Usage:`), empty `err`. [auto]
- [ ] **GNU-18** After `--help`, ignore other options and arguments — test: `cmd --help --no-such-flag bogus` prints help, exit 0, no error. [auto]
- [ ] **GNU-19** Bug-report address near the end of help — test: last lines contain `Report bugs to` or an issue URL or email. [auto]
- [ ] **GNU-20** Home page (and, for GNU packages, the general GNU help page) near the end — test: tail has a `home page:` line with a URL. [auto]

### 4.10 Table of Long Options

[Option-Table.html](https://www.gnu.org/prep/standards/html_node/Option-Table.html)

- [ ] **GNU-21** Use the table's names for their meanings (`--verbose`, `--quiet`, `--output`, `--force`, `--dry-run`, `--recursive`, `--all`) instead of synonyms — test: compare `--help` names with the table; meanings need review.
- [ ] **GNU-22** `--quiet` and `--silent` are synonyms — test: if help lists one, it lists the other, or `cmd --silent --help` is not rejected. [auto]
- [ ] **GNU-23** Send new long-option names and their meanings to bug-standards@gnu.org — test: process check (optional for non-GNU tools).

## GitHub CLI Primer (GHP)

[primer/design CLI foundations](https://github.com/primer/design/blob/main/content/native/cli/foundations.mdx).
Ids follow source order; anchors are GitHub heading slugs.

Covered by clig: GHP-01 object, action, values, flags (CLIG-SUB-02), GHP-07 spacing and layout
(CLIG-OUT-10), GHP-14 a flag for every prompt (CLIG-ARG-09), GHP-15 TTY and pipe output differ
(CLIG-OUT-01), GHP-16 no styling off a TTY (CLIG-OUT-12), GHP-22 `NO_COLOR` (CLIG-OUT-12), GHP-23
honour `EDITOR` (CLIG-ENV-05), flags always have a long `--` form and often a short one (CLIG-ARG-02),
chained short flags (`-sfv` is `-s -f -v`; POSIX-05), clear flag language and defaults (CLIG-ARG-07,
CLIG-HELP-01).

### Language

[#language](https://github.com/primer/design/blob/main/content/native/cli/foundations.mdx#language)

- [ ] **GHP-02** Modifiers of an action are flags, not sibling commands — test: tree has no `list-open`/`list-closed` style siblings.
- [ ] **GHP-03** Use the product's vocabulary and terms that can't be misread — test: terminology review of command and flag names.
- [ ] **GHP-04** Prefer short words and known shorthands; try several phrasings — test: review names for needlessly long words.

### Typography, accessibility and colour

[#typography](https://github.com/primer/design/blob/main/content/native/cli/foundations.mdx#typography),
[#accessibility](https://github.com/primer/design/blob/main/content/native/cli/foundations.mdx#accessibility),
[#color](https://github.com/primer/design/blob/main/content/native/cli/foundations.mdx#color)

- [ ] **GHP-05** Hierarchy from bold and spacing only; assume monospace, no specific font — test: visual review in several fonts.
- [ ] **GHP-06** Use `.` `,` `:` where a screen reader should pause, not layout alone — test: review or screen-reader test for run-together text.
- [ ] **GHP-08** Rely on the 8 basic ANSI colours; bright versions are allowed but less reliable; do not depend on 256 colours — test: `script -qc "cmd --help" /dev/null` output: fail on `\e[38;5;`/`\e[48;5;` or `\e[38;2;`/`\e[48;2;`, warn on 9x/10x SGR codes. [auto]
- [ ] **GHP-09** The 8 basic colours can be remapped by users, but that is their choice; use basic colour names semantically and expect shades to vary — test: check light and dark themes.
- [ ] **GHP-10** Colour reinforces meaning, never carries it alone — test: TTY output with ANSI stripped carries the same information as the `NO_COLOR=1` output (state words present). [auto]

### Iconography

[#iconography](https://github.com/primer/design/blob/main/content/native/cli/foundations.mdx#iconography)

- [ ] **GHP-11** Icons are Unicode symbols, always with text — test: each status symbol has words beside it.
- [ ] **GHP-12** Check mark for success (including a successful close or delete), never for failure; no alert symbol for close/delete — test: inspect leading symbols on success and failure paths.
- [ ] **GHP-13** Allow for weak Unicode fonts (Windows PowerShell default) — test: render there, or check ASCII fallbacks.

### Scriptability and machine output

[#in-terminal](https://github.com/primer/design/blob/main/content/native/cli/foundations.mdx#in-terminal),
[#differences-to-note-in-machine-output](https://github.com/primer/design/blob/main/content/native/cli/foundations.mdx#differences-to-note-in-machine-output)

- [ ] **GHP-17** Piped output spells state out instead of implying it with colour — test: piped list output has an explicit state word or column. [auto]
- [ ] **GHP-18** Piped columns are tab-separated — test: `cmd <list> | cat -A` shows `^I` between fields, not space runs or box characters. [auto]
- [ ] **GHP-19** Never truncate machine output — test: `COLUMNS=20 cmd <list> | cat` has no `…` or cut fields. [auto]
- [ ] **GHP-20** Exact (absolute) dates in machine output; ISO 8601/RFC 3339 is a suggestion here, not a Primer rule — test: piped output has no `ago`/`yesterday`; dates match ISO 8601. [auto]
- [ ] **GHP-21** No header row in machine output — test: first piped line is data, unlike the TTY first line. [auto] (see [Conflicts](#conflicts))

### Customizability

[#customizability](https://github.com/primer/design/blob/main/content/native/cli/foundations.mdx#customizability)

- [ ] **GHP-24** Offer customisation hooks (aliases, persistent config); assume users customise shell, terminal and OS — test: tree has alias/config groups; commands respect them.

## Conflicts

Default to clig.dev's position. Where clig.dev is silent, the earlier source in the precedence
order wins.

| Topic | Sources | Default |
|---|---|---|
| Option order | CLIG-ARG-13 any order; GNU-02 getopt allows anywhere, after operands too (GNU extension); POSIX-09 options before operands on the command line | clig.dev: accept flags before or after subcommands and operands; the synopsis lists options first. Wrappers stop at `--` (POSIX-10, 12F-06). |
| `FORCE_COLOR` | CLIG-ENV-05: `FORCE_COLOR` turns colour on and skips detection; CLIG-OUT-12: non-empty `NO_COLOR` turns it off; HRK-21 adds `COLOR=false`; 12F-13 adds `MYAPP_NOCOLOR`; clig.dev (Output) suggests `MYAPP_NO_COLOR` and deciding per stream (CLIG-OUT-12) | clig.dev: honour both, plus `--no-color` and an optional `MYAPP_NO_COLOR`. clig.dev doesn't say which wins when both are set; use the order in [colour-and-type](colour-and-type.md#turning-colour-off-and-on) and state it. |
| `-v` | CLIG-ARG-06: `-v` can mean verbose or version; 12F-07: `-V` for version; GNU-21: `--verbose` | clig.dev: `-v` is ambiguous; use it for version (with `-d` for verbose) or leave it unused. Provide `--version`; if there is a verbose mode, call it `--verbose` (GNU-21). |
| Bare command or group | CLIG-HELP-02 concise help when arguments are required; CLIG-HELP-03's example list includes bare `myapp` for full help (a tension inside clig.dev); 12F-01 full help for bare `cli`; 12F-25 no default action, list subcommands; CLIG-FUT-04 no catch-all subcommand; HRK-06 bare topic lists its items | clig.dev: when arguments are required and none are given, show concise help (description, one or two examples, flag descriptions unless there are many, pointer to `--help`); this does not apply to commands that are interactive by default. No default action comes from 12F-25. If you follow HRK-06, do it for every group ([command-design](command-design.md#command-structure)). |
| JSON off a TTY | CLIG-OUT-04 `--json` flag, CLIG-OUT-01 humans first; GHP-17–21 change presentation when piped | clig.dev: JSON via `--json` (CLIG-OUT-04); it is silent on switching format by TTY. Default: do not switch to JSON automatically when piped; only presentation changes (GHP-17–21; [command-design](command-design.md#agents-and-scripts)). |
| Headers when piped | 12F-20 headers by default, `--no-headers`; GHP-21 omit when piped | clig.dev is silent (CLIG-OUT-03 offers `--plain`); 12F ranks above Primer: keep headers, offer `--no-headers` or `--plain`. |
| Truncation | 12F-19 truncate by default, `--no-truncate`; GHP-19 never truncate machine output | Compatible: truncate only on a TTY, with a flag for full values. |
| Optional option-arguments | CLIG-ARG-12 `none` word for optional values; POSIX-07 no optional arguments | clig.dev: when "no value" is meaningful, use a sentinel word (`--proxy none`), not `[=VALUE]`. |
| Command name | CLIG-NAME-02 lowercase, dashes if needed; HRK-05 kebab-case; POSIX-01/02 2–9 lowercase letters and digits | clig.dev: lowercase, dashes only when needed. Report POSIX-01/02 as advisory. |

## Maps to SKILL.md checklist

| SKILL.md group | Ids |
|---|---|
| Command surface | CLIG-PHIL-06, CLIG-BAS-01, CLIG-ARG-01–07, CLIG-ARG-10–14, CLIG-SUB-01–03, CLIG-FUT-01–05, CLIG-CFG-01–06, CLIG-ENV-02, CLIG-ENV-04, CLIG-ENV-08, CLIG-NAME-01–04, HRK-03, HRK-05, HRK-06, 12F-06, 12F-07, 12F-26, POSIX-01–14, GNU-01–04, GNU-21, GNU-22, GHP-02–04, GHP-24 |
| Surface and non-TTY | CLIG-PHIL-01, CLIG-BAS-02–04, CLIG-HELP-11, CLIG-OUT-01, CLIG-OUT-13, CLIG-OUT-17, CLIG-ARG-08, CLIG-ARG-09, CLIG-INT-01–03, HRK-16, GNU-05–07, GNU-17, GNU-18 |
| Text output | CLIG-PHIL-03, CLIG-HELP-01–10, CLIG-DOC-01–03, CLIG-OUT-02–08, CLIG-OUT-15, CLIG-OUT-16, CLIG-ROB-01, HRK-07–09, HRK-12, HRK-13, HRK-25, HRK-26, 12F-03, 12F-17–21, GNU-08–16, GNU-19, GNU-20, GHP-17–21 |
| Layout and resize | CLIG-OUT-10, 12F-17 |
| Glyphs | CLIG-OUT-14, GHP-11, GHP-13 |
| Focus | none (no source item; rules come from the skill's references) |
| Keys and discoverability | CLIG-PHIL-02, CLIG-PHIL-04, CLIG-INT-04, 12F-16 |
| Colour and attributes | CLIG-OUT-11, CLIG-OUT-12, CLIG-ENV-05, HRK-19, HRK-20, GHP-05, GHP-08–10, GHP-12 |
| States and feedback | CLIG-PHIL-05, CLIG-OUT-09, CLIG-ERR-01–05, CLIG-ROB-02–08, 12F-09, 12F-10, 12F-22 |
| Rendering | CLIG-SIG-01, CLIG-SIG-02 |
| Accessibility | GHP-06, GHP-10 |
| Safety | CLIG-ARG-10, CLIG-CFG-05 |
| Outside the checklist | CLIG-FUT-06, CLIG-ENV-01, CLIG-ENV-03, CLIG-ENV-06, CLIG-ENV-07, CLIG-DIST-01, CLIG-DIST-02, CLIG-ANLY-01, CLIG-ANLY-02, HRK-04, HRK-28–31, 12F-23, GNU-23 |
