# Command design

The command surface (command names, arguments, flags, environment variables and config keys) is
the first interface a CLI user meets, and the one scripts and agents depend on most. Treat it as a
public API: every name you ship is one you're committing to keep working (clig.dev).

## Contents
- [Design steps for a command surface](#design-steps-for-a-command-surface)
- [Command structure](#command-structure)
- [Arguments](#arguments)
- [Flags](#flags)
- [Previews, plans and dangerous actions](#previews-plans-and-dangerous-actions)
- [Configuration and environment](#configuration-and-environment)
- [Exit codes](#exit-codes)
- [Compatibility and change](#compatibility-and-change)
- [Agents and scripts](#agents-and-scripts)
- [Sources](#sources)

## Design steps for a command surface

1. **Inventory** every command, positional argument, flag, env var and config key, with its
   meaning and default. Read the parser definitions, not only the docs.
2. **Choose the structure** (noun-verb or verb-noun) and the verb vocabulary, then map every
   command onto them. Note each irregular verb, near-synonym pair and command that is really a
   modifier of another.
3. **Normalise flags**: standard names, long forms, one name per concept across commands, `--no-X`
   for configurable booleans.
4. **Write the synopsis table**: one usage line per command in a single notation, plus the
   precedence order for settings and the exit codes.
5. **Plan the migration** for every rename: old form kept as an alias, a deprecation warning that
   names the replacement, and a removal condition.

## Command structure

- **One word order, everywhere.** Noun-verb (`gh pr create`, `docker container ls`) groups help by
  resource and is the more common choice (clig.dev). Verb-noun (`kubectl get pods`) works when a
  small fixed set of verbs applies the same way to an open-ended set of resource types. Mixing the
  two in one tool forces users to remember each command separately.
- **One verb vocabulary.** Reuse the same verbs for every noun: `list`, `show` (or `view`), `create`,
  `edit`, `delete`, `run`. Docker's move to management commands normalised `ps`, `images` and `rmi`
  into `container ls`, `image ls` and `image rm` for this reason. Similar commands behave alike:
  every `create` takes the same kinds of flags and prints the same shape of result (gh Primer).
- **No near-synonyms.** Pairs like `update`/`upgrade` or `show`/`view` in one tool guarantee
  confusion; pick one word or make the difference explicit in the name.
- **Modifiers are flags, not commands.** A variant of an action is a flag on that action
  (`run --dry-run`), not a sibling command (gh Primer).
- **Keep the tree shallow**: a group and a verb, at most one more level (oclif discourages going
  beyond 1–2 levels). Past a few dozen top-level commands, group them under nouns (Docker's stated
  reason: help clutter and poor tab completion).
- **Bare groups do one predictable thing.** Either list the group's items (Heroku: the bare topic
  lists, so never a `*:list` command) or print a short usage list of the group's verbs. Choose one
  behaviour for all groups.
- **No catch-all subcommand.** Routing unknown words to a default command (`tool foo` meaning
  `tool run foo`) means you can never add a command called `foo` without breaking scripts.
- **No inferred abbreviations.** Unique-prefix matching (`tool ins` for `install`) locks up every
  prefix forever. Offer explicit, documented aliases instead, and never let a user alias shadow a
  built-in command (Cargo).
- **Name the binary** with a short, lowercase, easy-to-type word that doesn't clash with common
  commands (POSIX: 2–9 lowercase letters and digits).

## Arguments

- **Prefer flags.** Flags are self-describing, order-independent and give better errors and
  completion (clig.dev, Heroku). Allow a positional argument only for the one obvious primary
  operand. Rule of thumb (12 Factor CLI): one kind of positional argument is fine, two are
  suspect, three are never good.
- **Several positionals only for the same kind of thing** (`rm a b c`). If they play different
  roles, they should be flags; the test is whether a user would hesitate over the order (Ubuntu
  CLI guidelines). `cp src dest` is the classic accepted exception.
- **One variadic positional, last.** Everything before it is required, so parsing stays
  unambiguous.
- **Operands are inputs.** Write output to stdout or to `-o`/`--output FILE`, so a misplaced operand
  can't overwrite a file (GNU).
- **`-` means stdin** (or stdout for an output file) and nothing else; **`--` ends options**, so
  operands starting with `-` can be passed. Wrappers put `--` before user-supplied operands.
- **Omitting the name can mean "all"** when that is safe (`kubectl get pods`), never for
  destructive verbs.

## Flags

- **Every short flag has a long form**; single letters only for frequently used flags, because the
  namespace is small (clig.dev, GNU).
- **Use standard names** with their standard meaning before inventing one:

  | Flag | Meaning |
  |---|---|
  | `-h`, `--help` | help, and nothing else; anywhere on the line, print help and exit |
  | `--version` | version on stdout, first line `NAME VERSION`, exit 0 |
  | `-a`, `--all` | include everything |
  | `-f`, `--force` | skip safety checks or confirmation |
  | `-n`, `--dry-run` | describe the changes without making them |
  | `-o`, `--output` | output file (or, in some tools, output format) |
  | `-q`, `--quiet` | less output |
  | `--verbose`, `-d`/`--debug` | more output |
  | `--json` | machine-readable output |
  | `--no-input` | never prompt |
  | `-y`, `--yes` | answer yes to confirmations |

  `-v` is ambiguous (verbose or version), so always provide the long forms `--verbose` and
  `--version`. GNU keeps a longer table of standard long options; check it before naming.
- **Long names** are kebab-case, one to three words, and accept both `--name value` and
  `--name=value` (glibc).
- **Negatable booleans.** Any boolean that is on by default, or that config or env can set, has a
  `--no-X` form so the command line can override it. Flags conflict by **last one wins**
  (`--color --no-color` is off; POSIX Guideline 11).
- **Order-independent.** `tool --flag sub` and `tool sub --flag` behave the same, because users edit
  the last command by appending flags (clig.dev). Wrappers that pass arguments to a child stop
  parsing at the first operand instead.
- **No optional values.** A flag either takes a value or doesn't (POSIX Guideline 7). When "no
  value" is meaningful, use a sentinel word (`--proxy none`).
- **Lists**: one comma-separated value (`--fields id,name`) or a repeatable flag, never a variable
  number of following words.
- **Validate at parse time**: enums, mutually exclusive and dependent flags declared in the parser,
  with a usage error naming the conflict. Keep "not given" distinct from "false" or "empty" so
  config and env defaults compose correctly.
- **Same concept, same flag** across every command, defined once in code and shared.
- **Secrets never in flags or env vars**, which leak into `ps`, shell history and child processes.
  Read them from a file (`--password-file`) or stdin (`--token-stdin`).

## Previews, plans and dangerous actions

- **Dry run.** Every command that changes things has `-n`/`--dry-run`, describing what would
  change. If there may ever be several depths of simulation (local only vs validated remotely),
  make it an enum from the start (`--dry-run=client|server`); kubectl had to widen a boolean over
  several releases.
- **Plan and apply.** For expensive or destructive operations, split preview and execution and let
  the preview be saved and applied exactly (`terraform plan -out=x` then `terraform apply x`), so
  what was reviewed is what runs.
- **Detailed exit codes for previews** (opt-in): 0 no changes, 1 error, 2 changes present
  (`terraform plan -detailed-exitcode`), so CI can branch without parsing output.
- **Fail closed.** With prompts disabled and no explicit approval, a destructive command refuses to
  proceed rather than assuming yes (terraform `-input=false`). Confirmation patterns by severity
  are in [keys-and-focus](keys-and-focus.md#confirmation).
- **Idempotent and re-runnable** where possible, so a retry after a failure or interrupt is safe.

## Configuration and environment

- **One precedence order, for every setting**: flags > environment > project config > user config >
  system config > built-in default (clig.dev; Docker and kubectl document the same order). Make it
  visible: a `config` listing that shows each value's source helps users debug
  (`git config --list --show-origin`).
- **Where a setting lives depends on how often it changes**: per invocation → a flag; per user or
  machine → env var or user config; shared by everyone on a project → a version-controlled project
  file (clig.dev).
- **User config under XDG**: `$XDG_CONFIG_HOME/<tool>/` (default `~/.config/<tool>/`), data under
  `~/.local/share/<tool>/`, not a new dotfile in `$HOME`.
- **Env var names** are uppercase letters, digits and underscores, prefixed with the tool name
  (`MYTOOL_CONFIG`), ideally derived mechanically from config keys (Cargo:
  `net.git-fetch-with-cli` ↔ `CARGO_NET_GIT_FETCH_WITH_CLI`). Respect the general ones instead of
  inventing equivalents: `NO_COLOR`, `EDITOR`, `PAGER`, `TMPDIR`, `HOME`, `HTTP(S)_PROXY`/`NO_PROXY`,
  `TERM`, `COLUMNS`.
- **A generic override** such as `--config KEY=VALUE` or `-c KEY=VALUE` lets any key be set for one
  run.
- **Global options are defined once** at the root and inherited by every subcommand (target or
  context, config location, verbosity); operation-specific flags stay on their command.
- **Ask before editing config that isn't yours** (shell profiles, git config) and say exactly what
  changes.

## Exit codes

- 0 success; 1 general failure; 2 usage error (bad flag or argument; picocli's default too).
- Distinct, documented codes for outcomes a caller will branch on (e.g. "changes present",
  "needs confirmation", "partial failure"), kept stable once released.
- Avoid 126, 127 and 128+n for your own failures; 128+n means death by signal n (130 after
  `ctrl+c`).

## Compatibility and change

- **The whole surface is a contract**: command names, flags, defaults, exit codes, env vars,
  config keys, `--json` fields and non-TTY output. Write down which parts scripts may rely on
  (gh's contributor rules list exactly these).
- **Human output may change; machine output only grows.** Scripts use `--json`/`--plain`; those
  change additively. Git's model goes further: a versioned stable format (`--porcelain=v2`) that
  ignores user config, plus `-z` for NUL-separated records.
- **Change additively.** Add a new flag rather than changing what an existing one means.
- **Restructure with aliases.** Keep old forms working, mark them deprecated in help, warn on use
  with the replacement named, and remove only after a published period (Docker kept its old
  top-level commands; kubectl's KEP-576 deprecated boolean `--dry-run` values and removed them two
  releases later). An opt-in setting can hide legacy commands from help
  (`DOCKER_HIDE_LEGACY_COMMANDS`).
- **No time bombs**: core behaviour doesn't depend on services that may disappear.

## Agents and scripts

AI agents are now frequent CLI users. Most of what helps them also helps scripts:

- **Flat flags beat JSON input blobs.** In a 2026 Microsoft experiment, constrained flat arguments
  were as correct or more correct than a single JSON payload across five models and 4–11× cheaper,
  mostly because of shell-escaping retries. Offer JSON input only as an optional extra.
- **Never block.** No prompt without a TTY; missing input fails with a message naming the flag.
  A confirmation an agent can't answer interactively returns a distinct exit code and the exact
  command to confirm (`--yes` or `--confirm=NAME`).
- **Structured, branchable failures.** Distinct exit codes and, with `--json`, errors as JSON with
  a code and a remedy, so the caller doesn't grep stderr.
- **Self-describing.** Complete `--help` at every level with examples, and `--json` field lists
  discoverable from the CLI itself (`gh ... --json` with no fields lists them).
- **Treat input as untrusted**: validate identifiers and paths and reject control characters, since
  generated arguments can be wrong in ways humans rarely are.
- **Machine output is opt-in by flag** (`--json`, `-o json`), not switched on silently when stdout
  isn't a TTY. Some agent-oriented CLIs default to JSON off a TTY, but changing data format by
  output device breaks the GNU device-independence principle and surprises scripts piping to
  `grep`.

## Sources

- clig.dev (arguments and flags, subcommands, configuration, environment variables, naming,
  future-proofing): https://clig.dev/
- POSIX.1-2024 Utility Syntax Guidelines: https://pubs.opengroup.org/onlinepubs/9799919799/basedefs/V1_chap12.html
- GNU Coding Standards, command-line interfaces and option table: https://www.gnu.org/prep/standards/html_node/Command_002dLine-Interfaces.html,
  https://www.gnu.org/prep/standards/html_node/Option-Table.html
- glibc argument syntax: https://sourceware.org/glibc/manual/latest/html_node/Argument-Syntax.html
- gitcli (abbreviation, `--no-`, `--end-of-options`): https://git-scm.com/docs/gitcli · git porcelain: https://git-scm.com/docs/git-status
- Heroku CLI style guide: https://devcenter.heroku.com/articles/cli-style-guide
- 12 Factor CLI Apps: https://charlesreid1.com/wiki/12_Factor_CLI_Apps
- GitHub CLI Primer and contributor docs: https://github.com/primer/design/blob/main/content/native/cli/foundations.mdx,
  https://github.com/cli/cli/blob/trunk/docs/command-line-syntax.md, https://github.com/cli/cli/blob/trunk/docs/command-development.md
- Docker management commands: https://www.docker.com/blog/whats-new-in-docker-1-13/, https://github.com/moby/moby/pull/26025,
  https://docs.docker.com/reference/cli/docker/
- kubectl conventions and KEP-576: https://kubernetes.io/docs/reference/kubectl/, https://www.kubernetes.dev/resources/keps/576/
- Terraform plan/apply: https://developer.hashicorp.com/terraform/cli/commands/plan
- Cargo config and aliases: https://doc.rust-lang.org/cargo/reference/config.html
- oclif topics and flags: https://oclif.io/docs/topics, https://oclif.io/docs/flags · picocli: https://picocli.info/
- Ubuntu CLI guidelines: https://discourse.ubuntu.com/t/command-structure/18556, https://discourse.ubuntu.com/t/positional-arguments/18574
- Agents: https://developer.microsoft.com/blog/dont-rewrite-your-cli-for-agents/, https://arcjet.com/blog/designing-a-cli-for-ai-agents,
  https://justin.poehnelt.com/posts/rewrite-your-cli-for-ai-agents/
