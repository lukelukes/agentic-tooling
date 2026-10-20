#!/usr/bin/env bash
# probe-cli.sh: probe a command-line tool from the outside against the [auto] items of
# references/sources-checklist.md. Prints one "STATUS ID evidence" line per item, then a
# summary. It runs only help, version and unknown-flag forms, the bare groups you name with
# --group, and the one read-only command you name with --safe-cmd. Every run has a timeout and
# stdin is /dev/null (or an idle pipe on a pseudo-terminal). Runs other than the --group runs and
# the safe command start in a scratch directory with a scratch HOME and XDG_* directories. All
# scratch files live in one mktemp directory that is removed on exit (kept if PROBE_KEEP is set).
set -u

PROG=${0##*/}
TIMEOUT=10
MAX_WALK=40
WALK=1
SAFE_SET=0
SAFE_RAW=
SAFE=()
GRPS=()

usage() {
  cat <<EOF
Usage: $PROG [OPTIONS] BINARY [PREFIX_ARGS...]

Probe a CLI against the [auto] items of references/sources-checklist.md and print
one line per item: PASS, FAIL, WARN or SKIP, the item id, and short evidence.

Options go before BINARY; every word after BINARY is passed to the tool.

Examples:
  $PROG --group remote git
  $PROG --group recipe --safe-cmd "recipe list --filter boot" ./bin/rewrite
  $PROG --safe-cmd "" mytool      # the bare command is read-only
  $PROG -- python3 -m mytool      # '--' before BINARY: no probe-option check

Options:
      --group SUB        a command group to probe; repeat for more ("a b" nests)
      --safe-cmd ARGS    a read-only command (the words after BINARY) the probe
                         may run piped, on a pty, with NO_COLOR, --no-input and
                         SIGINT; "" means the bare command
      --timeout N        seconds allowed per run (default: 10)
      --max-walk N       most subcommand help pages to read (default: 40)
      --no-walk          read only the root help and the --group help pages
      --self-test        check that the probe reports every [auto] id of the
                         checklist exactly once (it probes this script), then exit
  -h, --help             show this help and exit

What it runs: one unknown flag first (it stops if the tool accepts it
silently), --help, -h (unless help gives -h another meaning), SUB --help and
other help-mode forms, --version (and -V or a version command when help
documents them), each bare --group, and --safe-cmd. Every run has PAGER=cat,
COLUMNS=80 and TMPDIR set to the scratch directory. The --group runs (bare and
help forms) and the safe command run in the current directory with your HOME;
all other runs start in a scratch directory with a scratch HOME and XDG_*
directories.

Residual risk: a tool that stops parsing options at the first operand (BSD
getopt) may act on words such as 'zzqx-not-a-command' instead of printing
help. That happens in the scratch directory, but such a tool can still reach
absolute paths or the network.

Environment: PROBE_KEEP=1 keeps the scratch directory and prints its path.

Exit status: 0 when no item fails, 1 when one or more fail, 2 on a usage error
or when the tool looks unsafe to probe.
EOF
}

die() {
  printf '%s: %s\n' "$PROG" "$1" >&2
  printf "Run '%s --help' for usage.\n" "$PROG" >&2
  exit 2
}

is_count() { case $1 in '' | *[!0-9]* | 0*) return 1 ;; esac; }

# self_test: probe this script and compare the reported ids with the checklist's [auto] ids.
self_test() {
  local here me list want got dup
  here=$(cd "$(dirname "$0")" && pwd) || die "cannot find the script directory"
  me=$here/${0##*/}
  list=$here/../references/sources-checklist.md
  [ -f "$list" ] || die "cannot find $list"
  want=$(grep -E '^- \[ \] \*\*[A-Z0-9-]+\*\*.*\[auto\]' "$list" | sed -E 's/^- \[ \] \*\*([A-Z0-9-]+)\*\*.*/\1/' | sort)
  got=$("${BASH:-bash}" "$me" --timeout 5 --no-walk -- "$me" 2>/dev/null |
    awk '$1 ~ /^(PASS|FAIL|WARN|SKIP)$/ {print $2}' | sort)
  dup=$(printf '%s\n' "$got" | uniq -d)
  if [ -z "$dup" ] && [ "$want" = "$(printf '%s\n' "$got" | sort -u)" ]; then
    echo "self-test: ok, $(printf '%s\n' "$want" | grep -c .) [auto] ids, each reported once"
    return 0
  fi
  echo "self-test: mismatch (< in the checklist only, > in the probe only)"
  diff <(printf '%s\n' "$want") <(printf '%s\n' "$got" | sort -u) | grep '^[<>]'
  [ -z "$dup" ] || echo "reported more than once: $(printf '%s ' $dup)"
  return 1
}

DASHDASH=0
while [ $# -gt 0 ]; do
  case $1 in
    -h | --help) usage; exit 0 ;;
    --self-test) self_test; exit $? ;;
    --safe-cmd) [ $# -ge 2 ] || die "--safe-cmd needs a value"; SAFE_SET=1; SAFE_RAW=$2; shift 2 ;;
    --safe-cmd=*) SAFE_SET=1; SAFE_RAW=${1#*=}; shift ;;
    --group) [ $# -ge 2 ] && [ -n "$2" ] || die "--group needs a value"; GRPS+=("$2"); shift 2 ;;
    --group=*) [ -n "${1#*=}" ] || die "--group needs a value"; GRPS+=("${1#*=}"); shift ;;
    --timeout) { [ $# -ge 2 ] && is_count "$2"; } || die "--timeout needs a whole number of seconds"; TIMEOUT=$2; shift 2 ;;
    --timeout=*) is_count "${1#*=}" || die "--timeout needs a whole number of seconds"; TIMEOUT=${1#*=}; shift ;;
    --max-walk) { [ $# -ge 2 ] && is_count "$2"; } || die "--max-walk needs a number"; MAX_WALK=$2; shift 2 ;;
    --max-walk=*) is_count "${1#*=}" || die "--max-walk needs a number"; MAX_WALK=${1#*=}; shift ;;
    --no-walk) WALK=0; shift ;;
    --) DASHDASH=1; shift; break ;;
    -*) die "unknown option: $1" ;;
    *) break ;;
  esac
done
[ $# -ge 1 ] || die "missing BINARY"
command -v "$1" >/dev/null 2>&1 || die "not found or not executable: $1"
# Probe options after BINARY would reach the tool on every run; refuse them.
if [ "$DASHDASH" = 0 ]; then
  for a in "${@:2}"; do
    case $a in
      --group | --group=* | --safe-cmd | --safe-cmd=* | --timeout | --timeout=* | --max-walk | --max-walk=* | --no-walk)
        die "probe option '$a' after BINARY: put probe options before BINARY (or '--' before BINARY to pass it to the tool)" ;;
    esac
  done
fi
if command -v timeout >/dev/null 2>&1; then TO=timeout
elif command -v gtimeout >/dev/null 2>&1; then TO=gtimeout
else die "needs timeout(1) from coreutils (gtimeout on macOS)"
fi
CMD=("$@")
NAME=${CMD[${#CMD[@]}-1]##*/}
# Most runs start in a scratch directory, so a relative BINARY path becomes absolute.
case ${CMD[0]} in /*) ;; */*) CMD[0]=$PWD/${CMD[0]} ;; esac

if [ "$SAFE_SET" = 1 ] && [ -n "$SAFE_RAW" ]; then
  # xargs splits on quotes the way a shell does, without expanding anything. On an unbalanced
  # quote it still prints the words before the quote, so a failed xargs stops the probe.
  (set -o pipefail; printf '%s' "$SAFE_RAW" | xargs printf '%s\0' >/dev/null 2>&1) ||
    die "cannot parse --safe-cmd (check its quotes): $SAFE_RAW"
  while IFS= read -r -d '' w; do SAFE+=("$w"); done < <(printf '%s' "$SAFE_RAW" | xargs printf '%s\0')
fi

W=$(mktemp -d "${TMPDIR:-/tmp}/probe-cli.XXXXXX") || die "cannot create a scratch directory"
if [ -n "${PROBE_KEEP:-}" ]; then trap 'echo "# kept $W" >&2' EXIT; else trap 'rm -rf "$W"' EXIT; fi
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir -p "$W/tmp" "$W/bin" "$W/home" "$W/cwd"
export TMPDIR="$W/tmp" PAGER=cat MANPAGER=cat COLUMNS=80 LINES=24
unset NO_COLOR FORCE_COLOR CLICOLOR_FORCE
# The scratch HOME and XDG_* directories most runs get (CLIG-CFG-04 inspects them).
XDG_ENV=(HOME="$W/home" XDG_CONFIG_HOME="$W/home/xdg/config" XDG_CACHE_HOME="$W/home/xdg/cache"
  XDG_DATA_HOME="$W/home/xdg/data" XDG_STATE_HOME="$W/home/xdg/state")

ESC=$'\033'
CR=$'\r'
BS=$'\b'
BEL=$'\a'
BOGUS=--definitely-not-a-flag

PTYKIND=
if command -v script >/dev/null 2>&1; then
  if script --version 2>/dev/null | grep -q util-linux; then PTYKIND=linux; else PTYKIND=bsd; fi
fi

# ---------------------------------------------------------------------------- running
# now_ms: milliseconds since the epoch. Without bash 5, GNU date or perl only whole seconds are
# available; then COARSE=1 and the timing checks are skipped.
COARSE=0
if [ -n "${EPOCHREALTIME:-}" ]; then
  now_ms() { local t=${EPOCHREALTIME/[.,]/}; echo $((10#$t / 1000)); }
elif date +%s%N 2>/dev/null | grep -qE '^[0-9]{16,}$'; then
  now_ms() { local t; t=$(date +%s%N); echo $((10#$t / 1000000)); }
elif command -v perl >/dev/null 2>&1 && perl -MTime::HiRes -e 1 2>/dev/null; then
  now_ms() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }
else
  COARSE=1
  now_ms() { echo $(($(date +%s) * 1000)); }
fi

# run NAME [ENV...] -- ARGS...: run the tool with stdin /dev/null; keep out, err, rc, ms.
# With REAL=1 it runs in the current directory with the real HOME; otherwise it starts in the
# scratch directory with the scratch HOME and XDG_* directories.
run() {
  local name=$1 t0 dir=$W/cwd
  shift
  local envs=() henv=("${XDG_ENV[@]}")
  while [ $# -gt 0 ] && [ "$1" != -- ]; do envs+=("$1"); shift; done
  shift
  [ "${REAL:-0}" = 1 ] && { dir=$PWD; henv=(); }
  t0=$(now_ms)
  # The braces keep bash's "Killed" job notice off the probe's own stderr.
  { (cd "$dir" && exec "$TO" -k 2 "$TIMEOUT" env ${envs[@]+"${envs[@]}"} ${henv[@]+"${henv[@]}"} "${CMD[@]}" "$@") \
    </dev/null >"$W/$name.out" 2>"$W/$name.err"; } 2>/dev/null
  echo $? >"$W/$name.rc"
  echo $(($(now_ms) - t0)) >"$W/$name.ms"
  printf '%s\n' "$*" >"$W/$name.args"
}

# pty NAME [ENV...] -- ARGS...: the same on a pseudo-terminal (stdout and stderr merged).
# Stdin is an idle FIFO, so a tool that waits for terminal input hangs until the timeout.
# PTY_COLS sets the width; PTY_INT=1 types ctrl-c after 1 s, so the terminal sends SIGINT to
# the foreground process group, as a real ctrl-c does; PTY_PIPE=1 pipes stdout through cat, so
# only stderr is the terminal. REAL=1 works as in run().
pty() {
  local name=$1 a s dir=$W/cwd
  shift
  local envs=() henv=("${XDG_ENV[@]}")
  while [ $# -gt 0 ] && [ "$1" != -- ]; do envs+=("$1"); shift; done
  shift
  [ -n "$PTYKIND" ] || return 1
  [ "${REAL:-0}" = 1 ] && { dir=$PWD; henv=(); }
  rm -f "$W/$name.pid"
  # script(1) starts the shell as a session leader, so its pid is also the process group of the
  # tool; it is recorded so a timed-out run can be killed as a group.
  s="echo \$\$ >$(printf '%q' "$W/$name.pid"); cd $(printf '%q' "$dir") || exit 1"
  s+="; stty cols ${PTY_COLS:-80} rows 24 2>/dev/null; exec"
  s+=" env TERM=xterm-256color COLUMNS=${PTY_COLS:-80}"
  for a in ${envs[@]+"${envs[@]}"} ${henv[@]+"${henv[@]}"} "${CMD[@]}" "$@"; do s+=" $(printf '%q' "$a")"; done
  [ "${PTY_PIPE:-0}" = 1 ] && s+=" | cat"
  local t0 st kpid='' pg
  t0=$(now_ms)
  # A FIFO opened read-write never delivers data or EOF: an idle keyboard.
  [ -p "$W/idle" ] || mkfifo "$W/idle"
  if [ "${PTY_INT:-0}" = 1 ]; then
    (sleep 1 && printf '\003' 1<>"$W/idle") &
    kpid=$!
  fi
  if [ "$PTYKIND" = linux ]; then
    { SHELL=${BASH:-bash} "$TO" -k 2 "$TIMEOUT" script -qec "$s" /dev/null \
      <>"$W/idle" >"$W/$name.out" 2>&1; } 2>/dev/null
  else
    { "$TO" -k 2 "$TIMEOUT" script -q /dev/null "${BASH:-bash}" -c "$s" \
      <>"$W/idle" >"$W/$name.out" 2>&1; } 2>/dev/null
  fi
  st=$?
  [ -n "$kpid" ] && { kill "$kpid" 2>/dev/null; wait "$kpid" 2>/dev/null; }
  # On a timeout the tool, in its own session, may outlive script(1): kill its process group.
  case $st in 124 | 137)
    pg=$(cat "$W/$name.pid" 2>/dev/null)
    case $pg in '' | *[!0-9]*) ;; *) kill -KILL -- "-$pg" 2>/dev/null || kill -KILL "$pg" 2>/dev/null ;; esac ;;
  esac
  echo "$st" >"$W/$name.rc"
  echo $(($(now_ms) - t0)) >"$W/$name.ms"
  : >"$W/$name.err"
}

rc() { cat "$W/$1.rc" 2>/dev/null || echo -; }
ms() { cat "$W/$1.ms" 2>/dev/null || echo 0; }
ran() { [ -f "$W/$1.rc" ]; }
hung() { case $(rc "$1") in 124 | 137) return 0 ;; esac; return 1; }
# txt NAME: the file holding the output a reader would see (stdout, else stderr).
txt() { if [ -s "$W/$1.out" ]; then echo "$W/$1.out"; else echo "$W/$1.err"; fi; }
# strip FILE...: the text without OSC (e.g. hyperlinks), CSI and charset escapes, CR and overstrike.
strip() {
  LC_ALL=C sed -E -e "s/${ESC}\][^${BEL}${ESC}]*(${BEL}|${ESC}\\\\)?//g" -e "s/${ESC}\[[0-?]*[ -\/]*[@-~]//g" \
    -e "s/${ESC}[()][A-Za-z0-9]//g" -e "s/${ESC}[=>]//g" -e "s/$CR//g" -e "s/.${BS}//g" "$@"
}
same() { cmp -s <(strip "$1" | sed 's/[[:space:]]*$//') <(strip "$2" | sed 's/[[:space:]]*$//'); }
nlines() { strip "$1" | grep -c .; }
firstline() { strip "$1" | grep -m1 . | cut -c1-70; }
has_esc() { LC_ALL=C grep -q "$ESC" "$@"; }
has_csi() { LC_ALL=C grep -q "$ESC\[" "$@"; }
has_sgr_colour() { LC_ALL=C grep -qE "$ESC\[[0-9;]*m" "$@"; }
has_trace() {
  LC_ALL=C grep -qE 'Traceback \(most recent call last\)|[A-Za-z]Exception\b|Exception in thread|^panic: |goroutine [0-9]+ \[|^[[:space:]]+at [A-Za-z_$<][^ ]*(\(| \()' "$@"
}
has_usage() { strip "$1" | grep -qiE '^[[:space:]]*(usage|synopsis)\b'; }
mentions_help() { strip "$@" | grep -qE -- '--help|(^|[^a-z])-h([^a-z]|$)|\bhelp\b'; }

# ---------------------------------------------------------------------------- parsing help
# cmd_rows FILE: "names<TAB>description" for each row of a commands section. A row whose name
# starts uppercase counts only when its description starts in the same column as a lowercase
# row's and the line has one gap, so justified prose ("If  you  want") is not a command.
cmd_rows() {
  strip "$1" | awk '
    function flush() { if (pend != "") print "L\t" secn "\t" pcol "\t" pend "\t" pdesc; pend = "" }
    /^[[:space:]]*$/ { next }
    {
      match($0, /^[[:space:]]*/); ind = RLENGTH; line = substr($0, ind + 1)
      if (ind == 0) {
        flush()
        if (line ~ /:[[:space:]]*$/ || line ~ /^[A-Z][A-Z ]+$/) { sec = tolower(line); secn++; rind = -1 }
        next
      }
      if (sec !~ /command/) next
      if (pend != "" && pdesc == "" && ind > rind) { pdesc = line; next }
      if (rind >= 0 && ind > rind) next
      if (line ~ /^[A-Z][A-Za-z0-9_-]*[[:space:]][[:space:]]+[^[:space:]]/ && (rind < 0 || ind == rind)) {
        if (gsub(/[^[:space:]][[:space:]][[:space:]]+[^[:space:]]/, "&", line) > 1) next
        match(line, /[[:space:]][[:space:]]+/)
        print "U\t" secn "\t" (ind + RSTART + RLENGTH) "\t" substr(line, 1, RSTART - 1) "\t" substr(line, RSTART + RLENGTH)
        next
      }
      if (line ~ /^[a-z][A-Za-z0-9:_-]*(, ?[a-z][A-Za-z0-9_-]*)*([[:space:]][[:space:]]+.*)?$/ && line !~ /^[^ ]*:( |$)/ && (rind < 0 || ind == rind)) {
        flush(); rind = ind; n = line; d = ""; pcol = 0
        if (match(line, /[[:space:]][[:space:]]+/)) { n = substr(line, 1, RSTART - 1); d = substr(line, RSTART + RLENGTH); pcol = ind + RSTART + RLENGTH }
        pend = n; pdesc = d
      }
    }
    END { flush() }' | awk -F'\t' '
    { r[NR] = $0; k[NR] = $1; if ($1 == "L" && $3 > 0) col[$2, $3] = 1 }
    END { for (i = 1; i <= NR; i++) { split(r[i], f, "\t"); if (k[i] == "L" || ((f[2], f[3]) in col)) print f[4] "\t" f[5] } }'
}

# flag_rows FILE: "short<TAB>long<TAB>description<TAB>width" for each option row.
flag_rows() {
  strip "$1" | awk '
    function flush() { if (pend) print s "\t" l "\t" d "\t" wd; pend = 0 }
    /^[[:space:]]*$/ { next }
    {
      match($0, /^[[:space:]]*/); ind = RLENGTH; line = substr($0, ind + 1)
      if (pend && d == "" && ind > rind) { d = line; next }
      if (pend && d == "" && ind == rind && line !~ /^-/ && line !~ / /) next
      if (ind == 0 || ind > 8 || line !~ /^-/) { if (ind <= rind || ind == 0) flush(); next }
      flush(); pend = 1; rind = ind; wd = length($0)
      head = line; d = ""
      if (match(line, /[[:space:]][[:space:]]+/)) { head = substr(line, 1, RSTART - 1); d = substr(line, RSTART + RLENGTH) }
      if (d == "") {
        if (line ~ /\.$/) { pend = 0; next }
        nt = split(line, tk, " ")
        for (i = 1; i <= nt; i++) if (tk[i] !~ /^([-<\[|,(A-Z]|$)/) { pend = 0; next }
      }
      s = ""; l = ""
      if (match(head, /^-[A-Za-z0-9?]([^A-Za-z0-9-]|$)/)) s = substr(head, 2, 1)
      else if (match(head, /[ ,|]-[A-Za-z0-9]([^A-Za-z0-9-]|$)/)) s = substr(head, RSTART + 2, 1)
      if (match(head, /--(\[no-\])?[A-Za-z0-9][A-Za-z0-9-]*/)) { l = substr(head, RSTART, RLENGTH); sub(/\[no-\]/, "", l) }
    }
    END { flush() }'
}

# usage_lines FILE: the synopsis lines of a help page.
usage_lines() {
  strip "$1" | awk '
    /^[[:space:]]*(usage|Usage|USAGE):?/ { on = 1; print; next }
    /^SYNOPSIS/ { on = 1; next }
    on && /^[[:space:]]*$/ { on = 0 }
    on && /^[[:space:]]/ { print }
    on && /^[^[:space:]]/ { on = 0 }'
}

# ---------------------------------------------------------------------------- reporting
NP=0 NF=0 NW=0 NS=0
report() {
  local st=$1 id=$2 ev
  shift 2
  ev=$(printf '%s' "$*" | tr '\n\t' '  ' | LC_ALL=C tr -d '\000-\037\177' | cut -c1-200)
  printf '%s %s %s\n' "$st" "$id" "$ev"
  case $st in
    PASS) NP=$((NP + 1)) ;;
    FAIL) NF=$((NF + 1)) ;;
    WARN) NW=$((NW + 1)) ;;
    *) NS=$((NS + 1)) ;;
  esac
}
# worst S1 S2...: the most severe status.
worst() {
  local s r=PASS
  for s in "$@"; do
    case $s in FAIL) r=FAIL ;; WARN) [ "$r" = FAIL ] || r=WARN ;; esac
  done
  echo "$r"
}

# ---------------------------------------------------------------------------- the runs
printf '# %s: probing %s (timeout %ss, pty: %s)\n' "$PROG" "${CMD[*]}" "$TIMEOUT" "${PTYKIND:-none}"

# The unknown flag goes first: a tool that accepts it silently probably ignores its arguments and
# would run its real action on every probe below.
run bogus -- "$BOGUS"
if hung bogus; then
  printf '%s: %s did not return within %ss for an unknown flag; it may ignore its arguments. Not probing.\n' "$PROG" "$NAME" "$TIMEOUT" >&2
  exit 2
fi
if [ "$(rc bogus)" = 0 ] && ! strip "$W/bogus.out" "$W/bogus.err" |
  grep -qiE 'usage|error|unknown|unrecogni[sz]ed|invalid|illegal|unexpected|no such|not (a |an )?(valid|recogni[sz]ed|supported|found|allowed)|help'; then
  printf '%s: %s exits 0 with no usage or error text for %s; it may ignore unknown flags. Not probing.\n' "$PROG" "$NAME" "$BOGUS" >&2
  exit 2
fi
run help -- --help
run ver -- --version
run help_extra -- --help "$BOGUS" bogus-operand
run help_twice -- --help --help
run ver_extra -- --version "$BOGUS" bogus-operand
run help_c40 COLUMNS=40 -- --help
run ver_de -u LC_ALL -u LC_MESSAGES -u LANGUAGE LANG=de_DE.UTF-8 -- --version
for i in 2 3; do run "help_t$i" -- --help; run "ver_t$i" -- --version; done

run cfg_help "${XDG_ENV[@]}" -- --help
run cfg_ver "${XDG_ENV[@]}" -- --version

if [ "${#CMD[@]}" -eq 1 ]; then
  real=$(command -v "${CMD[0]}")
  case $real in /*) ;; *) real=$PWD/$real ;; esac
  ln -s "$real" "$W/bin/othername"
  SAVED=("${CMD[@]}")
  CMD=("$W/bin/othername")
  run ver_link -- --version
  CMD=("${SAVED[@]}")
fi

if [ -n "$PTYKIND" ]; then
  pty pty_help -- --help
  pty pty_help_nc NO_COLOR=1 -- --help
  pty pty_help_dumb TERM=dumb -- --help
  pty pty_bogus -- "$BOGUS"
  PTY_PIPE=1 pty pty_bogus_pipe -- "$BOGUS"
fi

HELPF=$(txt help)
cmd_rows "$HELPF" >"$W/root.cmds"
cut -f1 "$W/root.cmds" | tr ',' '\n' | tr -d ' ' | grep . >"$W/root.names"
flag_rows "$HELPF" >"$W/root.flags"
ALLROOT=$(strip "$HELPF")
help_lists() { printf '%s\n' "$ALLROOT" | grep -qE -- "$1"; }
HAS_HELP_CMD=0
if grep -qx help "$W/root.names" || help_lists "(^|[[:space:]'\`])$NAME help( |$)"; then HAS_HELP_CMD=1; fi
HAS_VERBOSE=0
cut -f2 "$W/root.flags" | grep -qx -- --verbose && HAS_VERBOSE=1
[ "$HAS_HELP_CMD" = 1 ] && run helpcmd -- help
# -h runs only when the root help does not give it another meaning (shutdown -h, sort -h, ls -h).
H_OTHER=$(awk -F'\t' '$1 == "h" && (($2 != "" && $2 != "--help") || ($2 == "" && tolower($3) !~ /help/)) {print "-h " $2 " " $3; exit}' "$W/root.flags")
H_RUN=0
if [ -z "$H_OTHER" ]; then run h -- -h; H_RUN=1; fi

# -V and a version command run only when the root help documents them as version.
if awk -F'\t' '$1 == "V" && tolower($3 $2) ~ /version/' "$W/root.flags" | grep -q .; then run ver_V -- -V; fi
if awk -F'\t' '$1 ~ /(^|, ?)version(,|$)/' "$W/root.cmds" | grep -q .; then run ver_cmd -- version; fi

# The corpus: every help page read, as "label<TAB>run-name".
: >"$W/corpus"
[ -s "$HELPF" ] && printf '%s\t%s\n' "$NAME" help >>"$W/corpus"
NRUN=0
help_of() { # help_of RUNNAME WORDS...: read "WORDS --help" into the corpus
  local r=$1
  shift
  run "$r" -- "$@" --help
  NRUN=$((NRUN + 1))
  if [ "$(rc "$r")" = 0 ] && [ -s "$(txt "$r")" ]; then printf '%s\t%s\n' "$NAME $*" "$r" >>"$W/corpus"; fi
}

# Group runs use the current directory and HOME: a group may need a project (git remote).
REAL=1
gi=0
for g in ${GRPS[@]+"${GRPS[@]}"}; do
  read -r -a G <<<"$g"
  run "g${gi}_bare" -- "${G[@]}"
  help_of "g${gi}_help" "${G[@]}"
  [ "$H_RUN" = 1 ] && run "g${gi}_h" -- "${G[@]}" -h
  run "g${gi}_hpre" -- --help "${G[@]}"
  run "g${gi}_bogus" -- "${G[@]}" "$BOGUS"
  run "g${gi}_flaghelp" -- "${G[@]}" "$BOGUS" --help
  if [ "$HAS_VERBOSE" = 1 ]; then
    run "g${gi}_vpre" -- --verbose "${G[@]}" --help
    run "g${gi}_vpost" -- "${G[@]}" --help --verbose
  fi
  [ "$HAS_HELP_CMD" = 1 ] && run "g${gi}_helpcmd" -- help "${G[@]}"
  [ -n "$PTYKIND" ] && pty "g${gi}_ptybare" -- "${G[@]}"
  if [ "$WALK" = 1 ]; then
    ci=0
    while IFS= read -r c; do
      [ "$NRUN" -lt "$MAX_WALK" ] || break
      [ "$c" = help ] && continue
      help_of "g${gi}_c${ci}" "${G[@]}" "$c"
      ci=$((ci + 1))
    done < <(cmd_rows "$(txt "g${gi}_help")" | cut -f1 | sed 's/,.*//')
  fi
  gi=$((gi + 1))
done
REAL=0
NG=$gi

if [ "$WALK" = 1 ]; then
  wi=0
  while IFS= read -r c; do
    [ "$NRUN" -lt "$MAX_WALK" ] || break
    [ "$c" = help ] && continue
    skip=0
    for g in ${GRPS[@]+"${GRPS[@]}"}; do [ "$g" = "$c" ] && skip=1; done
    [ "$skip" = 1 ] && continue
    help_of "w${wi}" "$c"
    wi=$((wi + 1))
  done < <(cut -f1 "$W/root.cmds" | sed 's/,.*//')
fi

# Typo, unknown word and prefix forms, all in help mode so nothing executes.
TARGET=
for c in ${GRPS[@]+"${GRPS[@]}"} $(sed 's/,.*//' "$W/root.names"); do
  case $c in *' '*) continue ;; esac
  [ "${#c}" -ge 4 ] && [ "$c" != help ] && { TARGET=$c; break; }
done
if [ -n "$TARGET" ]; then
  k=$((${#TARGET} / 2))
  TYPO=${TARGET:0:k}${TARGET:k+1}
  PREFIX=${TARGET:0:3}
  run typo -- "$TYPO" --help
  run prefix -- "$PREFIX" --help
  run target -- "$TARGET" --help
fi
run unkword -- zzqx-not-a-command --help

# The safe command runs in the current directory with the real HOME (it may need a project).
if [ "$SAFE_SET" = 1 ]; then
  REAL=1 run safe -- ${SAFE[@]+"${SAFE[@]}"}
  REAL=1 run safe_nc NO_COLOR=1 -- ${SAFE[@]+"${SAFE[@]}"}
  REAL=1 run safe_c20 COLUMNS=20 -- ${SAFE[@]+"${SAFE[@]}"}
  REAL=1 run safe_c200 COLUMNS=200 -- ${SAFE[@]+"${SAFE[@]}"}
  REAL=1 run cfg_safe "${XDG_ENV[@]}" -- ${SAFE[@]+"${SAFE[@]}"}
  help_lists '--no-input' && REAL=1 run safe_ni -- ${SAFE[@]+"${SAFE[@]}"} --no-input
  if [ -n "$PTYKIND" ]; then
    REAL=1 pty safe_pty -- ${SAFE[@]+"${SAFE[@]}"}
    REAL=1 pty safe_pty_nc NO_COLOR=1 -- ${SAFE[@]+"${SAFE[@]}"}
    REAL=1 PTY_COLS=60 pty safe_pty60 -- ${SAFE[@]+"${SAFE[@]}"}
    REAL=1 PTY_INT=1 pty safe_int -- ${SAFE[@]+"${SAFE[@]}"}
  else
    t0=$(now_ms)
    { "$TO" --preserve-status -s INT -k 3 1 "${CMD[@]}" ${SAFE[@]+"${SAFE[@]}"} </dev/null >"$W/safe_int.out" 2>&1; } 2>/dev/null
    echo $? >"$W/safe_int.rc"
    echo $(($(now_ms) - t0)) >"$W/safe_int.ms"
  fi
  # The help of the safe command's subcommand path joins the corpus.
  SP=()
  for w in ${SAFE[@]+"${SAFE[@]}"}; do case $w in -*) break ;; *) SP+=("$w") ;; esac; done
  if [ "${#SP[@]}" -gt 0 ] && ! grep -qxF "$NAME ${SP[*]}" <(cut -f1 "$W/corpus"); then help_of safe_help "${SP[@]}"; fi
fi

# Everything collected: all help text, all flag rows, all command names.
: >"$W/all.help"
: >"$W/all.flags"
: >"$W/all.cmds"
while IFS=$'\t' read -r label r; do
  f=$(txt "$r")
  strip "$f" >>"$W/all.help"
  flag_rows "$f" | awk -v l="$label" 'BEGIN { OFS = "\t" } { print l, $0 }' >>"$W/all.flags"
  cmd_rows "$f" | awk -v l="$label" 'BEGIN { OFS = "\t" } { print l, $0 }' >>"$W/all.cmds"
done <"$W/corpus"
NCORP=$(grep -c . "$W/corpus")
cut -f2 "$W/all.cmds" | tr ',' '\n' | tr -d ' ' | grep . | sort -u >"$W/all.names"
corpus_has() { grep -qE -- "$1" "$W/all.help"; }
# GNU-22: on each page (up to 3) whose option rows list only one of --quiet/--silent, try the
# other spelling in help mode with that page's words.
: >"$W/qs.pages"
si=0
while IFS=$'\t' read -r label r; do
  [ "$si" -lt 3 ] || break
  q=$(flag_rows "$(txt "$r")" | cut -f2 | grep -cxE -- '--(quiet|silent)')
  [ "$q" -gt 0 ] || continue
  read -r -a PW <<<"${label#"$NAME"}"
  if flag_rows "$(txt "$r")" | cut -f2 | grep -qx -- --quiet && flag_rows "$(txt "$r")" | cut -f2 | grep -qx -- --silent; then
    printf '%s\tboth\t-\n' "$label" >>"$W/qs.pages"
  else
    other=--silent
    flag_rows "$(txt "$r")" | cut -f2 | grep -qx -- --silent && other=--quiet
    run "qs$si" -- ${PW[@]+"${PW[@]}"} "$other" --help
    printf '%s\t%s\tqs%s\n' "$label" "$other" "$si" >>"$W/qs.pages"
  fi
  si=$((si + 1))
done <"$W/corpus"

# Runs that read no help and could wait on stdin: bare groups and the safe command.
WAITRUNS=()
for ((i = 0; i < NG; i++)); do WAITRUNS+=("g${i}_bare"); done
[ "$SAFE_SET" = 1 ] && WAITRUNS+=(safe safe_nc)
ran safe_ni && WAITRUNS+=(safe_ni)

# ============================================================================ the checks
echo "# clig.dev"

# CLIG-PHIL-01
if [ "$SAFE_SET" = 1 ]; then
  if hung safe; then report FAIL CLIG-PHIL-01 "'${SAFE_RAW}' piped with stdin /dev/null hung (timeout ${TIMEOUT}s)"
  elif has_esc "$W/safe.out" "$W/safe.err"; then report FAIL CLIG-PHIL-01 "piped '${SAFE_RAW}' output contains ESC"
  elif [ "$(rc safe)" != 0 ]; then report FAIL CLIG-PHIL-01 "piped '${SAFE_RAW}' exit $(rc safe) for a read-only command"
  else report PASS CLIG-PHIL-01 "piped '${SAFE_RAW}': exit 0, no ESC, $(ms safe) ms"
  fi
elif hung help || has_esc "$W/help.out"; then report FAIL CLIG-PHIL-01 "piped --help hung or contains ESC"
else report PASS CLIG-PHIL-01 "piped --help clean (only help probed; give --safe-cmd)"
fi

# CLIG-PHIL-02
p=()
[ "$(rc help)" = 0 ] || p+=("--help exit $(rc help)")
[ "$(rc ver)" = 0 ] || p+=("--version exit $(rc ver)")
if [ "$H_RUN" = 1 ]; then same "$(txt h)" "$(txt help)" || p+=("-h differs from --help"); else p+=("-h means something else: $H_OTHER"); fi
if [ "${#p[@]}" -gt 0 ]; then report FAIL CLIG-PHIL-02 "${p[*]}"
else report PASS CLIG-PHIL-02 "-h = --help, --version exit 0 (-- , - and -ab not probed)"
fi

# CLIG-PHIL-04
p=()
s=PASS
ALLROUTE=0
help_lists 'help (-a|--all)|--all-commands|all (available )?commands' && ALLROUTE=1
for g in ${GRPS[@]+"${GRPS[@]}"}; do
  first=${g%% *}
  if ! grep -qx -- "$first" "$W/root.names"; then
    s=$(worst "$s" WARN)
    if [ "$ALLROUTE" = 1 ]; then p+=("'$first' not in root help, which points to a full command list")
    else p+=("'$first' not listed in root help"); fi
  fi
done
badp=()
while IFS= read -r f; do
  r=${f%.rc}; r=${r##*/}
  case $r in g*_help | g*_c* | w* | safe_help) [ "$(cat "$f")" = 0 ] || badp+=("$(cat "$W/$r.args")") ;; esac
done < <(find "$W" -maxdepth 1 -name '*.rc' | sort)
[ "${#badp[@]}" = 0 ] || { p+=("${#badp[@]} help pages exit non-zero: $(printf "'%s' " "${badp[@]:0:3}")"); s=FAIL; }
nodesc=$(awk -F'\t' '$3 == ""' "$W/all.cmds" | wc -l)
[ "$nodesc" = 0 ] || { p+=("$nodesc command rows without description"); s=FAIL; }
if [ "${#p[@]}" -gt 0 ]; then report "$s" CLIG-PHIL-04 "${p[*]}"
elif [ ! -s "$W/root.names" ]; then report PASS CLIG-PHIL-04 "no subcommands listed in --help"
else report PASS CLIG-PHIL-04 "$(grep -c . "$W/root.names") root commands, $NCORP help pages read, all described"
fi

# CLIG-PHIL-05
if has_trace "$W/bogus.out" "$W/bogus.err" "$W/help_twice.out" "$W/help_twice.err"; then
  report FAIL CLIG-PHIL-05 "stack trace on unknown or repeated flag: $(cat "$W/bogus.out" "$W/bogus.err" | grep -m1 -E 'Exception|Traceback|panic|^[[:space:]]+at ' | cut -c1-80)"
elif [ "$(rc bogus)" = 0 ]; then report FAIL CLIG-PHIL-05 "unknown flag accepted (exit 0)"
elif [ "$(rc help_twice)" != 0 ]; then report WARN CLIG-PHIL-05 "--help --help exit $(rc help_twice)"
else report PASS CLIG-PHIL-05 "unknown flag exit $(rc bogus), repeated --help exit 0, no trace (empty strings not probed)"
fi

# CLIG-BAS-02
p=()
[ "$(rc help)" = 0 ] || p+=("--help exit $(rc help)")
[ "$(rc ver)" = 0 ] || p+=("--version exit $(rc ver)")
case $(rc bogus) in 0 | 124 | 137) p+=("unknown flag exit $(rc bogus)") ;; esac
if [ "${#p[@]}" -gt 0 ]; then report FAIL CLIG-BAS-02 "${p[*]}"
else report PASS CLIG-BAS-02 "--help 0, --version 0, usage error (unknown flag) $(rc bogus); compare with a runtime error's code by hand"
fi

# CLIG-BAS-03
p=()
[ -s "$W/help.out" ] || p+=("--help wrote nothing to stdout")
[ -s "$W/ver.out" ] || p+=("--version wrote nothing to stdout")
if [ "${#p[@]}" -gt 0 ]; then report FAIL CLIG-BAS-03 "${p[*]}"
else report PASS CLIG-BAS-03 "--help and --version on stdout"
fi

# CLIG-BAS-04
if [ ! -s "$W/bogus.err" ]; then report FAIL CLIG-BAS-04 "unknown-flag error not on stderr"
elif [ -s "$W/bogus.out" ]; then report FAIL CLIG-BAS-04 "unknown flag also wrote $(nlines "$W/bogus.out") lines to stdout"
else report PASS CLIG-BAS-04 "error on stderr, stdout empty: $(firstline "$W/bogus.err")"
fi

# CLIG-HELP-01
p=()
s=PASS
[ "$(rc help)" = 0 ] || { p+=("--help exit $(rc help)"); s=FAIL; }
has_usage "$HELPF" || { p+=("no Usage line"); s=FAIL; }
[ -s "$W/root.flags" ] || { p+=("no option rows"); s=$(worst "$s" WARN); }
if [ "$HAS_HELP_CMD" = 1 ] && [ "$(rc helpcmd)" != 0 ]; then p+=("'help' exit $(rc helpcmd)"); s=FAIL; fi
if [ "$H_RUN" = 1 ]; then [ "$(rc h)" = 0 ] || { p+=("-h exit $(rc h)"); s=FAIL; }; fi
report "$s" CLIG-HELP-01 "${p[*]:-usage, $(grep -c . "$W/root.flags") options, $(grep -c . "$W/root.names") commands}"

# CLIG-HELP-02 (bare groups, and the bare command when --safe-cmd "")
BARES=()
for ((i = 0; i < NG; i++)); do BARES+=("g${i}_bare"); done
[ "$SAFE_SET" = 1 ] && [ "${#SAFE[@]}" = 0 ] && BARES+=(safe)
if [ "${#BARES[@]}" = 0 ]; then report SKIP CLIG-HELP-02 "give --group, or --safe-cmd '' for the bare command"
else
  st=PASS ev=()
  for b in "${BARES[@]}"; do
    if hung "$b"; then st=FAIL; ev+=("$b: hung"); continue; fi
    if has_trace "$W/$b.out" "$W/$b.err"; then st=FAIL; ev+=("$b: stack trace"); continue; fi
    f=$(txt "$b"); where=stdout; [ -s "$W/$b.out" ] || where=stderr
    kind=listing
    [ "$(rc "$b")" = 0 ] || kind=error
    has_usage "$f" && kind=usage
    n=$(nlines "$f")
    ev+=("$b: $kind on $where, exit $(rc "$b"), $n lines")
    if [ "$n" -gt 40 ]; then st=$(worst "$st" WARN); ev+=("(long dump)"); fi
    if [ "$kind" != listing ] && ! mentions_help "$f"; then st=$(worst "$st" WARN); ev+=("(no --help hint)"); fi
  done
  report "$st" CLIG-HELP-02 "${ev[*]}"
fi

# CLIG-HELP-03
p=()
s=PASS
if [ "$H_RUN" = 1 ]; then same "$(txt h)" "$(txt help)" || { p+=("root -h != --help"); s=FAIL; }
else p+=("-h overloaded ($H_OTHER; see CLIG-ARG-06)"); s=FAIL; fi
for ((i = 0; i < NG; i++)); do
  if [ "$H_RUN" = 1 ]; then same "$(txt "g${i}_h")" "$(txt "g${i}_help")" || { p+=("${GRPS[$i]} -h != --help"); s=FAIL; }; fi
  if ran "g${i}_helpcmd" && { [ "$(rc "g${i}_helpcmd")" != 0 ] || [ ! -s "$(txt "g${i}_helpcmd")" ]; }; then
    p+=("'help ${GRPS[$i]}' exit $(rc "g${i}_helpcmd")"); s=$(worst "$s" WARN)
  fi
  if [ "$(rc "g${i}_flaghelp")" != 0 ]; then p+=("'${GRPS[$i]} $BOGUS --help' exit $(rc "g${i}_flaghelp") (try a real flag)"); s=$(worst "$s" WARN); fi
done
report "$s" CLIG-HELP-03 "${p[*]:--h = --help at root and for $NG groups$([ "$HAS_HELP_CMD" = 1 ] && echo ", 'help SUB' works")}"

# CLIG-HELP-04
if help_lists 'https?://|[Ii]ssues|[Ss]upport|[Ff]eedback|[Rr]eport bugs'; then
  report PASS CLIG-HELP-04 "$(printf '%s\n' "$ALLROOT" | grep -m1 -oE 'https?://[^ )>]+|[Ii]ssues|[Ss]upport|[Ff]eedback|[Rr]eport bugs')"
else report WARN CLIG-HELP-04 "root help has no URL or issues/support/feedback mention"
fi

# CLIG-HELP-05
nlink=0
while IFS=$'\t' read -r _ r; do strip "$(txt "$r")" | grep -q 'https://' && nlink=$((nlink + 1)); done <"$W/corpus"
if [ "$nlink" = 0 ]; then report WARN CLIG-HELP-05 "no https:// link in $NCORP help pages"
elif [ "$nlink" -lt "$NCORP" ]; then report WARN CLIG-HELP-05 "https:// link in $nlink of $NCORP help pages"
else report PASS CLIG-HELP-05 "https:// link in all $NCORP help pages"
fi

# CLIG-HELP-06
exl=$(printf '%s\n' "$ALLROOT" | grep -n -m1 -iE '^[[:space:]]*examples?:?[[:space:]]*$|^[[:space:]]+\$ ' | cut -d: -f1)
if [ -n "$exl" ]; then report PASS CLIG-HELP-06 "examples at line $exl of $(printf '%s\n' "$ALLROOT" | grep -c .) in root help"
else report WARN CLIG-HELP-06 "no EXAMPLES section in root help"
fi

# CLIG-HELP-09
if has_esc "$W/help.out" "$W/help.err"; then report FAIL CLIG-HELP-09 "piped --help contains ESC"
elif ran pty_help && has_sgr_colour "$W/pty_help.out"; then report PASS CLIG-HELP-09 "styled on a TTY, plain when piped"
else report PASS CLIG-HELP-09 "piped --help has no ESC"
fi

# CLIG-HELP-10
if [ -z "$TARGET" ]; then report SKIP CLIG-HELP-10 "no command name of 4+ letters to misspell"
else
  f="$W/typo.err"; [ -s "$f" ] || f="$W/typo.out"
  if [ "$(rc typo)" = 0 ] && same "$(txt typo)" "$(txt target)"; then report FAIL CLIG-HELP-10 "'$TYPO --help' accepted as '$TARGET'"
  elif [ "$(rc typo)" != 0 ] && { strip "$f" | grep -qiE "did you mean|similar|maybe you meant|perhaps" ||
    strip "$f" | grep -F -- "$TYPO" | grep -qF -- "$TARGET"; }; then report PASS CLIG-HELP-10 "'$TYPO --help': $(firstline "$f")"
  elif [ "$(rc typo)" != 0 ]; then report WARN CLIG-HELP-10 "'$TYPO --help' rejected (exit $(rc typo)) with no suggestion"
  else report WARN CLIG-HELP-10 "'$TYPO --help' exit 0 printing other help; check 'cmd $TYPO' by hand"
  fi
fi

# CLIG-HELP-11
PTYBARES=()
for ((i = 0; i < NG; i++)); do PTYBARES+=("g${i}_ptybare"); done
[ "$SAFE_SET" = 1 ] && [ "${#SAFE[@]}" = 0 ] && PTYBARES+=(safe_pty)
if [ -z "$PTYKIND" ]; then report SKIP CLIG-HELP-11 "no script(1) for a pseudo-terminal"
elif [ "${#PTYBARES[@]}" = 0 ]; then report SKIP CLIG-HELP-11 "give --group or --safe-cmd ''"
else
  hb=()
  for b in "${PTYBARES[@]}"; do hung "$b" && hb+=("$b"); done
  if [ "${#hb[@]}" -gt 0 ]; then report FAIL CLIG-HELP-11 "waited for terminal input: ${hb[*]}"
  else report PASS CLIG-HELP-11 "${#PTYBARES[@]} bare runs on a pty returned without input"
  fi
fi

# CLIG-DOC-02 and CLIG-DOC-03
MANP=$(man -w "$NAME" 2>/dev/null | head -1)
deep=0
while IFS=$'\t' read -r _ r; do [ "$r" != help ] && ! same "$(txt "$r")" "$HELPF" && deep=$((deep + 1)); done <"$W/corpus"
if [ "$deep" -gt 0 ] || [ -n "$MANP" ]; then report PASS CLIG-DOC-02 "$deep subcommand help pages${MANP:+, man page $MANP}"
else report WARN CLIG-DOC-02 "no subcommand help pages and no man page"
fi
ev=()
s=PASS
if [ -n "$MANP" ]; then ev+=("man page $MANP"); else ev+=("no man page"); s=WARN; fi
for ((i = 0; i < NG; i++)); do
  if ran "g${i}_helpcmd"; then
    if [ "$(rc "g${i}_helpcmd")" = 0 ]; then ev+=("'help ${GRPS[$i]}' works"); else ev+=("'help ${GRPS[$i]}' exit $(rc "g${i}_helpcmd")"); s=WARN; fi
  fi
done
report "$s" CLIG-DOC-03 "${ev[*]}"

# Help pages of list-type commands.
: >"$W/list.help"
while IFS=$'\t' read -r label r; do
  case " $label " in *' list '* | *' ls '* | *' history '* | *' status '* | *' search '*) strip "$(txt "$r")" >>"$W/list.help" ;; esac
done <"$W/corpus"
ran safe_help && strip "$(txt safe_help)" >>"$W/list.help"
list_has() { grep -qE -- "$1" "$W/list.help"; }

# CLIG-OUT-03
if [ ! -s "$W/list.help" ]; then report SKIP CLIG-OUT-03 "n/a: no list-type command found"
elif list_has '--(plain|porcelain|format|json|no-headers?|tsv|csv|output)\b'; then
  report PASS CLIG-OUT-03 "list help offers $(grep -oE -- '--(plain|porcelain|format|json|no-headers?|tsv|csv|output)\b' "$W/list.help" | head -1)"
else report WARN CLIG-OUT-03 "list help offers no --plain or equivalent"
fi

# CLIG-OUT-04
if corpus_has '--json\b|--format[ =]json|--output[ =]json|-o json'; then report PASS CLIG-OUT-04 "--json documented (jq round trip not run)"
else report WARN CLIG-OUT-04 "no --json in $NCORP help pages"
fi

# CLIG-OUT-12
p=()
has_esc "$W/help.out" "$W/help.err" && p+=("piped --help has ESC")
if [ -n "$PTYKIND" ]; then
  has_sgr_colour "$W/pty_help_nc.out" && p+=("NO_COLOR=1 --help on a pty has colour")
  has_csi "$W/pty_help_dumb.out" && p+=("TERM=dumb --help on a pty has ESC[")
  ran safe_pty_nc && has_sgr_colour "$W/safe_pty_nc.out" && p+=("NO_COLOR=1 '${SAFE_RAW}' on a pty has colour")
  coltty=no; has_sgr_colour "$W/pty_help.out" && coltty=yes
  # Per stream: an error coloured on a terminal should stay coloured when only stdout is piped.
  errcol=no; has_sgr_colour "$W/pty_bogus.out" && errcol=yes
  errpipe=no; has_sgr_colour "$W/pty_bogus_pipe.out" && errpipe=yes
fi
if [ "${#p[@]}" -gt 0 ]; then report FAIL CLIG-OUT-12 "${p[*]}"
elif [ -n "$PTYKIND" ] && [ "$errcol" = yes ] && [ "$errpipe" = no ]; then
  report WARN CLIG-OUT-12 "stderr colour dropped when only stdout is piped ('$BOGUS | cat' on a pty); decide per stream"
elif [ -n "$PTYKIND" ]; then report PASS CLIG-OUT-12 "piped, NO_COLOR and TERM=dumb plain (colour on plain pty: $coltty; stderr colour with stdout piped: $errpipe of $errcol)"
else report PASS CLIG-OUT-12 "piped --help plain (no pty for NO_COLOR/TERM=dumb)"
fi

# CLIG-OUT-13
CURSOR="$ESC\[[0-9]*[ABCDGHJK]|$ESC\[\?25[lh]|$ESC\[[0-9]*;[0-9]*H"
if [ "$SAFE_SET" != 1 ]; then report SKIP CLIG-OUT-13 "give --safe-cmd"
elif LC_ALL=C grep -q "$CR" "$W/safe.out" "$W/safe.err" || LC_ALL=C grep -qE "$CURSOR" "$W/safe.out" "$W/safe.err"; then
  report FAIL CLIG-OUT-13 "redirected '${SAFE_RAW}' has \\r or cursor escapes"
else report PASS CLIG-OUT-13 "redirected '${SAFE_RAW}': no \\r, no cursor escapes"
fi

# CLIG-OUT-16
# Log-style: INFO/DEBUG/TRACE level prefixes or timestamps. A plain "ERROR: ..." message is an
# ordinary error; a bracketed [ERROR] or [WARN] level is only worth a look.
LOGRE='^[[:space:]]*\[?(INFO|DEBUG|TRACE)\]?[]:[:space:]]|^\[?[0-9]{4}-[0-9]{2}-[0-9]{2}[T ][0-9]{2}:[0-9]{2}|^\[?[0-9]{2}:[0-9]{2}:[0-9]{2}'
LVLRE='^[[:space:]]*\[(ERROR|WARN|WARNING)\]'
errs=("$W/bogus.err")
[ "$SAFE_SET" = 1 ] && errs+=("$W/safe.err")
if strip "${errs[@]}" | grep -qE "$LOGRE"; then report FAIL CLIG-OUT-16 "log-style stderr: $(strip "${errs[@]}" | grep -m1 -E "$LOGRE" | cut -c1-80)"
elif strip "${errs[@]}" | grep -qE "$LVLRE"; then report WARN CLIG-OUT-16 "bracketed level on stderr (review): $(strip "${errs[@]}" | grep -m1 -E "$LVLRE" | cut -c1-80)"
else report PASS CLIG-OUT-16 "no log prefixes or timestamps on stderr$([ "$SAFE_SET" = 1 ] || echo ' (unknown flag only)')"
fi

# CLIG-ERR-01
if has_trace "$W/bogus.out" "$W/bogus.err"; then report FAIL CLIG-ERR-01 "raw exception for an unknown flag"
elif [ ! -s "$W/bogus.err" ] && [ ! -s "$W/bogus.out" ]; then report FAIL CLIG-ERR-01 "unknown flag gives no message"
elif mentions_help "$W/bogus.err" "$W/bogus.out"; then report PASS CLIG-ERR-01 "plain message with a hint (missing file and bad value not probed)"
else report WARN CLIG-ERR-01 "message has no hint: $(firstline "$(txt bogus)")"
fi

# CLIG-ARG-02 (also GNU-03)
shortonly=$(awk -F'\t' '$2 != "" && $3 == "" {print $1 " -" $2}' "$W/all.flags" | sort -u)
if [ -n "$shortonly" ]; then
  ARG02=(FAIL "$(printf '%s\n' "$shortonly" | grep -c .) short-only options: $(printf '%s\n' "$shortonly" | head -4 | tr '\n' ';')")
else ARG02=(PASS "every short option has a long form ($(grep -c . "$W/all.flags") option rows)")
fi
report "${ARG02[0]}" CLIG-ARG-02 "${ARG02[1]}"

# CLIG-ARG-05
multi=$(while IFS=$'\t' read -r label r; do
  usage_lines "$(txt "$r")" | sed -E 's/\[-[^]]*\]//g; s/--?[A-Za-z0-9-]+[= ]<[^>]*>//g; s/--?[A-Za-z0-9-]+=[A-Z_]+//g' |
    grep -oE '<[a-z][a-z0-9_-]*>|\b[A-Z][A-Z0-9_]{1,}\b' |
    grep -vxE 'COMMAND|SUBCOMMAND|OPTIONS?|ARGS?|FLAGS|USAGE|SYNOPSIS|<command>|<args>|<options>' | sort -u |
    awk -v l="$label" 'NF {a = a " " $0; n++} END {if (n > 1) print l ":" a}'
done <"$W/corpus")
if [ -n "$multi" ]; then report WARN CLIG-ARG-05 "several positional roles (review): $(printf '%s\n' "$multi" | head -3 | tr '\n' ';')"
else report PASS CLIG-ARG-05 "at most one positional role per usage line"
fi

# CLIG-ARG-06
STD='a:--all d:--debug f:--force h:--help n:--dry-run o:--output p:--port q:--quiet u:--user'
bad=() hbad=()
for pair in $STD; do
  sl=${pair%%:*} want=${pair#*:}
  while IFS= read -r got; do
    [ -n "$got" ] || continue
    if [ "$sl" = h ]; then hbad+=("-h=$got"); else bad+=("-$sl=$got"); fi
  done < <(awk -F'\t' -v s="$sl" -v w="$want" '$2 == s && $3 != "" && $3 != w {print $3}' "$W/all.flags" | sort -u)
done
DRY=$(awk -F'\t' '$3 ~ /^--(dryrun|dry|simulate|noop|no-op|what-if|whatif)$/ {print $3}' "$W/all.flags" | sort -u | tr '\n' ' ')
[ -n "$DRY" ] && bad+=("dry run spelled $DRY(standard: --dry-run)")
if [ "${#hbad[@]}" -gt 0 ]; then report FAIL CLIG-ARG-06 "-h does not mean help: ${hbad[*]} ${bad[*]}"
elif [ "${#bad[@]}" -gt 0 ]; then report WARN CLIG-ARG-06 "non-standard meanings: $(printf '%s ' "${bad[@]}" | cut -c1-150)"
else report PASS CLIG-ARG-06 "short letters match the standard list"
fi

# CLIG-ARG-09 and CLIG-INT-01
if [ "${#WAITRUNS[@]}" = 0 ]; then
  report SKIP CLIG-ARG-09 "give --group or --safe-cmd"
  report SKIP CLIG-INT-01 "give --group or --safe-cmd"
else
  hb=()
  for b in "${WAITRUNS[@]}"; do hung "$b" && hb+=("$b"); done
  if [ "${#hb[@]}" -gt 0 ]; then
    report FAIL CLIG-ARG-09 "hung with stdin /dev/null: ${hb[*]}"
    report FAIL CLIG-INT-01 "waited for input off a TTY: ${hb[*]}"
  else
    report PASS CLIG-ARG-09 "${#WAITRUNS[@]} runs with stdin /dev/null returned (prompted-value flags not checked)"
    report PASS CLIG-INT-01 "${#WAITRUNS[@]} runs off a TTY returned without prompting"
  fi
fi

# CLIG-ARG-11
if corpus_has "(^|[[:space:]'\"\`(])-([[:space:]'\"\`),]|$).*(stdin|stdout|standard (in|out))|(stdin|stdout|standard (in|out)).*(^|[[:space:]'\"\`(])-([[:space:]'\"\`),]|$)"; then
  report PASS CLIG-ARG-11 "help documents '-' for stdin/stdout (not run)"
elif corpus_has '<file>|\bFILE\b|--file\b|--output\b|--input\b|\bPATH\b'; then report WARN CLIG-ARG-11 "file arguments documented, '-' for stdin/stdout not mentioned"
else report SKIP CLIG-ARG-11 "n/a: no file arguments in help"
fi

# CLIG-ARG-13
if [ "$NG" = 0 ]; then report SKIP CLIG-ARG-13 "give --group"
else
  p=()
  for ((i = 0; i < NG; i++)); do
    same "$(txt "g${i}_hpre")" "$(txt "g${i}_help")" || p+=("'--help ${GRPS[$i]}' != '${GRPS[$i]} --help'")
    if ran "g${i}_vpre"; then
      same "$(txt "g${i}_vpre")" "$(txt "g${i}_help")" || p+=("'--verbose ${GRPS[$i]} --help' differs")
      same "$(txt "g${i}_vpost")" "$(txt "g${i}_help")" || p+=("'${GRPS[$i]} --help --verbose' differs")
    fi
  done
  if [ "${#p[@]}" -gt 0 ]; then report WARN CLIG-ARG-13 "${p[*]}"
  else report PASS CLIG-ARG-13 "help agrees in every order tried$([ "$HAS_VERBOSE" = 1 ] || echo ' (no --verbose to move)')"
  fi
fi

# CLIG-ARG-14
sec=$(awk -F'\t' 'tolower($3) ~ /^--([a-z-]*-)?(password|passwd|token|secret|api-?key)$/ {print $1 " " $3}' "$W/all.flags" | sort -u)
if [ -n "$sec" ]; then report FAIL CLIG-ARG-14 "secret taken as a flag value: $(printf '%s\n' "$sec" | head -3 | tr '\n' ';')"
else report PASS CLIG-ARG-14 "no --password/--token/--secret/--api-key flags"
fi

# CLIG-INT-02
if corpus_has '--no-input\b|--non-interactive\b|--batch\b|--no-prompt\b|--assume-yes\b|--yes\b'; then
  iev="$(grep -oE -- '--no-input|--non-interactive|--batch|--no-prompt|--assume-yes|--yes' "$W/all.help" | head -1) documented"
  if ran safe_ni && hung safe_ni; then report FAIL CLIG-INT-02 "$iev, but '${SAFE_RAW} --no-input' hung"
  else report PASS CLIG-INT-02 "$iev$(ran safe_ni && echo ", '${SAFE_RAW} --no-input' exit $(rc safe_ni)") (fail-and-name-the-flag on a prompting command not probed)"
  fi
else report WARN CLIG-INT-02 "no --no-input or equivalent in help"
fi

# CLIG-SUB-01
if [ "$NCORP" -lt 2 ]; then report SKIP CLIG-SUB-01 "needs subcommand help pages"
else
  shortc=$(awk -F'\t' '$2 != "" && $3 != "" {print $2 "\t" $3}' "$W/all.flags" | sort -u |
    awk -F'\t' '{n[$1]++; v[$1] = v[$1] " " $2} END {for (s in n) if (n[s] > 1) print "-" s ":" v[s]}' | sort)
  longs=$(cut -f3 "$W/all.flags" | grep . | sort -u)
  pref=$(printf '%s\n' "$longs" | awk 'NF {a[NR] = $0} END {for (i in a) for (j in a) if (i != j && length(a[i]) >= 5 && index(a[j], a[i]) == 1 && substr(a[j], length(a[i]) + 1, 1) != "-") print a[i] "/" a[j]}' | sort -u)
  if [ -n "$shortc$pref" ]; then
    report WARN CLIG-SUB-01 "review: $(printf '%s\n' "$shortc" | head -3 | tr '\n' ';') $(printf '%s\n' "$pref" | head -3 | tr '\n' ' ')"
  else report PASS CLIG-SUB-01 "short letters and long names consistent across $NCORP pages"
  fi
fi

# CLIG-SUB-02
SYN='list,ls delete,remove,rm,destroy,del create,new,add,make show,get,view,describe,info,inspect update,edit,modify'
mixed=()
for set in $SYN; do
  used=()
  for v in ${set//,/ }; do grep -qx -- "$v" "$W/all.names" && used+=("$v"); done
  [ "${#used[@]}" -gt 1 ] && mixed+=("$(
    IFS=/
    echo "${used[*]}"
  )")
done
if [ ! -s "$W/all.names" ]; then report SKIP CLIG-SUB-02 "n/a: no subcommands"
elif [ "${#mixed[@]}" -gt 0 ]; then report WARN CLIG-SUB-02 "mixed verbs for one action (review): ${mixed[*]}"
else report PASS CLIG-SUB-02 "$(grep -c . "$W/all.names") names, one verb per action (word order not checked)"
fi

# CLIG-SUB-03
pairs=$(awk '
  function lev(a, b,   i, j, la, lb, d, c, x) {
    la = length(a); lb = length(b)
    for (i = 0; i <= la; i++) d[i, 0] = i
    for (j = 0; j <= lb; j++) d[0, j] = j
    for (i = 1; i <= la; i++) for (j = 1; j <= lb; j++) {
      c = substr(a, i, 1) != substr(b, j, 1); x = d[i-1, j] + 1
      if (d[i, j-1] + 1 < x) x = d[i, j-1] + 1
      if (d[i-1, j-1] + c < x) x = d[i-1, j-1] + c
      d[i, j] = x
    }
    return d[la, lb]
  }
  NF { n[++k] = $0 }
  END {
    for (i = 1; i <= k; i++) for (j = i + 1; j <= k; j++) {
      a = n[i]; b = n[j]
      if ((a == "update" && b == "upgrade") || (a == "upgrade" && b == "update")) { print a "/" b; continue }
      if (length(a) >= 4 && length(b) >= 4 && lev(a, b) <= 2) print a "/" b
    }
  }' "$W/all.names")
if [ ! -s "$W/all.names" ]; then report SKIP CLIG-SUB-03 "n/a: no subcommands"
elif [ -n "$pairs" ]; then report WARN CLIG-SUB-03 "similar names (review): $(printf '%s\n' "$pairs" | head -6 | tr '\n' ' ')"
else report PASS CLIG-SUB-03 "no near-identical names among $(grep -c . "$W/all.names")"
fi

# CLIG-ROB-01
report SKIP CLIG-ROB-01 "needs a bad value for a real flag; not run"

# Timings: the median of three runs each.
median() { printf '%s\n' "$@" | sort -n | sed -n 2p; }
TH=$(median "$(ms help)" "$(ms help_t2)" "$(ms help_t3)")
TV=$(median "$(ms ver)" "$(ms ver_t2)" "$(ms ver_t3)")
TM=$TH
[ "$TV" -gt "$TM" ] && TM=$TV
# CLIG-ROB-02
if [ "$COARSE" = 1 ]; then report SKIP CLIG-ROB-02 "only whole-second timing available (no bash 5, GNU date or perl)"
elif [ "$TM" -ge 1000 ]; then report FAIL CLIG-ROB-02 "--help ${TH} ms, --version ${TV} ms (median of 3)"
elif [ "$TM" -gt 200 ]; then report WARN CLIG-ROB-02 "--help ${TH} ms, --version ${TV} ms (aim for ~100 ms)"
else report PASS CLIG-ROB-02 "--help ${TH} ms, --version ${TV} ms"
fi

# CLIG-FUT-04
if hung unkword; then report FAIL CLIG-FUT-04 "'zzqx-not-a-command --help' hung"
elif [ "$(rc unkword)" != 0 ] && strip "$(txt unkword)" | grep -q zzqx-not-a-command; then report PASS CLIG-FUT-04 "'zzqx-not-a-command --help' rejected, exit $(rc unkword): $(firstline "$(txt unkword)")"
elif [ "$(rc unkword)" != 0 ]; then report WARN CLIG-FUT-04 "'zzqx-not-a-command --help' exit $(rc unkword) without naming the word"
else report WARN CLIG-FUT-04 "'zzqx-not-a-command --help' exit $(rc unkword); check 'cmd zzqx-not-a-command' by hand"
fi

# CLIG-FUT-05
if [ -z "$TARGET" ]; then report SKIP CLIG-FUT-05 "no command name of 4+ letters"
elif grep -qx -- "$PREFIX" "$W/root.names"; then report PASS CLIG-FUT-05 "'$PREFIX' is a documented alias or command"
elif [ "$(rc prefix)" = 0 ] && same "$(txt prefix)" "$(txt target)"; then report FAIL CLIG-FUT-05 "undocumented prefix '$PREFIX' expands to '$TARGET'"
else report PASS CLIG-FUT-05 "'$PREFIX --help' not taken as '$TARGET' (exit $(rc prefix))"
fi

# CLIG-CFG-04
outside=$(cd "$W/home" && find . -mindepth 1 \( -path ./xdg -o -path ./.config -o -path ./.cache -o -path ./.local \) -prune -o -print | head -5 | tr '\n' ' ')
dotcfg=$(cd "$W/home" && find ./.config ./.cache ./.local -mindepth 1 -maxdepth 1 2>/dev/null | head -3 | tr '\n' ' ')
inxdg=$(cd "$W/home" && find ./xdg -mindepth 2 -maxdepth 2 2>/dev/null | head -3 | tr '\n' ' ')
if [ -n "$outside" ]; then report FAIL CLIG-CFG-04 "wrote outside XDG dirs under HOME: $outside"
elif [ -n "$dotcfg" ]; then report FAIL CLIG-CFG-04 "ignored XDG_* variables, wrote $dotcfg"
elif [ -n "$inxdg" ]; then report PASS CLIG-CFG-04 "wrote only under XDG dirs: $inxdg"
else report PASS CLIG-CFG-04 "nothing written to a scratch HOME$([ "$SAFE_SET" = 1 ] || echo ' (help and version only)')"
fi

# CLIG-ENV-02
envnames=$(grep -oE "\\\$\\{?[A-Za-z_][A-Za-z0-9_]*" "$W/all.help" | tr -d "\${" | sort -u)
envnames=$(printf '%s\n' "$envnames" | grep '[A-Z]')
badenv=$(printf '%s\n' "$envnames" | grep . | grep -vE '^[A-Z_][A-Z0-9_]*$' | tr '\n' ' ')
if [ -z "$envnames" ]; then report SKIP CLIG-ENV-02 "n/a: no \$VAR documented in help (lowercase \$names taken as shell placeholders)"
elif [ -n "$badenv" ]; then report FAIL CLIG-ENV-02 "bad env var names: $badenv"
else report PASS CLIG-ENV-02 "$(printf '%s\n' "$envnames" | tr '\n' ' ')"
fi

# CLIG-ENV-05
p=()
s=PASS
if [ -n "$PTYKIND" ]; then
  has_sgr_colour "$W/pty_help_nc.out" && { p+=("NO_COLOR ignored"); s=FAIL; }
  has_csi "$W/pty_help_dumb.out" && { p+=("TERM=dumb ignored"); s=FAIL; }
else p+=("no pty for NO_COLOR/TERM"); fi
w80=$(strip "$HELPF" | awk '{ if (length > m) m = length } END { print m + 0 }')
w40=$(strip "$(txt help_c40)" | awk '{ if (length > m) m = length } END { print m + 0 }')
if [ "$w40" -le 40 ]; then p+=("COLUMNS=40 wraps help to $w40")
elif [ "$w40" -lt "$w80" ]; then p+=("COLUMNS=40 narrows help to $w40")
else p+=("COLUMNS=40 ignored (width $w40)"); s=$(worst "$s" WARN); fi
report "$s" CLIG-ENV-05 "${p[*]}; PAGER=cat, TMPDIR scratch"

# CLIG-SIG-01 (130 = 128+SIGINT is a shell convention, not a clig.dev rule: other codes only warn)
if [ "$SAFE_SET" != 1 ]; then report SKIP CLIG-SIG-01 "give --safe-cmd"
else
  sr=$(rc safe_int)
  hid=0 shown=0
  LC_ALL=C grep -q "$ESC\[?25l" "$W/safe_int.out" && hid=1
  LC_ALL=C grep -q "$ESC\[?25h" "$W/safe_int.out" && shown=1
  if [ "$(ms safe)" -lt 1200 ] && ! hung safe; then report SKIP CLIG-SIG-01 "'${SAFE_RAW}' ends in $(ms safe) ms, before the 1 s SIGINT"
  elif hung safe_int; then report FAIL CLIG-SIG-01 "still running ${TIMEOUT}s after SIGINT; killed"
  elif [ "$hid" = 1 ] && [ "$shown" = 0 ]; then report FAIL CLIG-SIG-01 "exit $sr after SIGINT, cursor left hidden"
  elif [ "$sr" != 130 ]; then report WARN CLIG-SIG-01 "exit $sr after SIGINT (130 is the usual convention)"
  else report PASS CLIG-SIG-01 "SIGINT after 1 s: exit 130${PTYKIND:+, on a pty}$([ "$hid" = 1 ] && echo ', cursor restored')"
  fi
fi

# CLIG-NAME-02
badn=$( { echo "$NAME"; cat "$W/all.names"; } | grep -vE '^[a-z][a-z-]*$' | sort -u | head -5 | tr '\n' ' ')
if [ -n "$badn" ]; then report FAIL CLIG-NAME-02 "names not lowercase letters and dashes: $badn"
else report PASS CLIG-NAME-02 "$NAME and $(grep -c . "$W/all.names") subcommand names"
fi

echo "# Heroku CLI style guide"

# HRK-05
badn=$( { echo "$NAME"; cat "$W/all.names"; } | grep -vE '^[a-z]+(-[a-z]+)*$' | sort -u | head -5 | tr '\n' ' ')
if [ -n "$badn" ]; then report FAIL HRK-05 "not kebab-case: $badn"
else report PASS HRK-05 "all name segments kebab-case"
fi

# HRK-06
ev=()
s=PASS
grep -qx list "$W/all.names" && { ev+=("separate 'list' command"); s=WARN; }
for ((i = 0; i < NG; i++)); do
  f=$(txt "g${i}_bare")
  if has_usage "$f"; then ev+=("bare '${GRPS[$i]}' prints usage"); s=WARN
  elif hung "g${i}_bare"; then ev+=("bare '${GRPS[$i]}' hung"); s=WARN
  elif [ "$(rc "g${i}_bare")" != 0 ]; then ev+=("bare '${GRPS[$i]}' exit $(rc "g${i}_bare"): $(firstline "$f")"); s=WARN
  else ev+=("bare '${GRPS[$i]}' lists"); fi
done
[ "$NG" = 0 ] && [ "$s" = PASS ] && { s=SKIP; ev+=("give --group"); }
report "$s" HRK-06 "${ev[*]} (clig default: concise help; see Conflicts)"

# HRK-07
if [ ! -s "$W/all.cmds" ]; then report SKIP HRK-07 "n/a: no command rows"
elif [ "$nodesc" -gt 0 ]; then report FAIL HRK-07 "$nodesc command rows lack a description: $(awk -F'\t' '$3 == "" {print $2}' "$W/all.cmds" | head -3 | tr '\n' ' ')"
else report PASS HRK-07 "$(grep -c . "$W/all.cmds") command rows described"
fi

# HRK-08
long=$(while IFS=$'\t' read -r label r; do strip "$(txt "$r")" | awk -v l="$label" 'length > 80 {n++} END {if (n) print l ": " n}'; done <"$W/corpus")
if [ -n "$long" ]; then report WARN HRK-08 "lines over 80 columns: $(printf '%s\n' "$long" | head -4 | tr '\n' ';')"
else report PASS HRK-08 "all help lines within 80 columns ($NCORP pages)"
fi

# HRK-09
nd=$(awk -F'\t' '$3 != ""' "$W/all.cmds" | wc -l)
bd=$(awk -F'\t' '$3 != "" && ($3 ~ /^[A-Z]/ || $3 ~ /\.$/)' "$W/all.cmds" | wc -l)
if [ "$nd" = 0 ]; then report SKIP HRK-09 "n/a: no command descriptions"
elif [ "$bd" -gt 0 ]; then report WARN HRK-09 "$bd of $nd command descriptions start uppercase or end with '.'"
else report PASS HRK-09 "$nd command descriptions lowercase, no trailing '.'"
fi

# HRK-12
nf=$(grep -c . "$W/all.flags")
nfd=$(awk -F'\t' '$4 == ""' "$W/all.flags" | wc -l)
bf=$(awk -F'\t' '$4 != "" && ($4 ~ /^[A-Z]/ || $4 ~ /\.$/)' "$W/all.flags" | wc -l)
wf=$(awk -F'\t' '$5 > 80' "$W/all.flags" | wc -l)
if [ "$nf" = 0 ]; then report SKIP HRK-12 "n/a: no option rows"
elif [ "$nfd" -gt 0 ]; then report FAIL HRK-12 "$nfd of $nf option rows lack a description"
elif [ "$bf" -gt 0 ] || [ "$wf" -gt 0 ]; then report WARN HRK-12 "$bf of $nf option descriptions start uppercase or end with '.', $wf over 80 columns"
else report PASS HRK-12 "$nf option rows described, lowercase, within 80 columns"
fi

# HRK-13 and 12F-03
COMPL=0
if grep -qxE 'completions?' "$W/all.names" || corpus_has '--completions?\b|generate-completion|completion script'; then COMPL=1; fi
if [ "$COMPL" = 1 ]; then
  report PASS HRK-13 "completion documented (value completion not checked)"
else report WARN HRK-13 "no completion command or flag in help"
fi

# Checks of the safe command's output need a run that worked and printed something.
SAFE_WHY=
if [ "$SAFE_SET" != 1 ]; then SAFE_WHY="give --safe-cmd (a read-only list)"
elif hung safe; then SAFE_WHY="safe command hung (see CLIG-PHIL-01)"
elif [ "$(rc safe)" != 0 ]; then SAFE_WHY="safe command failed (exit $(rc safe); see CLIG-PHIL-01)"
elif [ ! -s "$W/safe.out" ] && [ ! -s "$W/safe.err" ]; then SAFE_WHY="safe command printed nothing"
fi

# HRK-16
if [ -n "$SAFE_WHY" ]; then report SKIP HRK-16 "$SAFE_WHY"
elif [ ! -s "$W/safe.out" ]; then report FAIL HRK-16 "'${SAFE_RAW}' exit 0 but printed its output to stderr only"
else report PASS HRK-16 "$(nlines "$W/safe.out") lines on stdout, $(nlines "$W/safe.err") on stderr"
fi

echo "# 12 Factor CLI Apps"

# 12F-03
if [ "$COMPL" = 1 ]; then report PASS 12F-03 "completion documented (script not generated)"
else report WARN 12F-03 "no completion command or flag in help"
fi

# 12F-06
report SKIP 12F-06 "needs 'cmd <harmless> -- --not-a-flag'; operands may execute, not run"

# 12F-07
ev=("--version exit $(rc ver)")
s=PASS
[ "$(rc ver)" = 0 ] && strip "$W/ver.out" | grep -qE '[0-9]+\.[0-9]+' || s=FAIL
if ran ver_V; then
  if [ "$(rc ver_V)" = 0 ] && strip "$W/ver_V.out" | grep -qE '[0-9]+\.[0-9]+'; then ev+=("-V ok"); else ev+=("-V exit $(rc ver_V)"); s=FAIL; fi
else ev+=("no -V"); s=$(worst "$s" WARN); fi
if ran ver_cmd; then
  if [ "$(rc ver_cmd)" = 0 ]; then ev+=("version command ok"); else ev+=("version command exit $(rc ver_cmd)"); s=FAIL; fi
elif [ -s "$W/root.names" ]; then ev+=("no version command"); s=$(worst "$s" WARN); fi
report "$s" 12F-07 "${ev[*]}"

# 12F-10
e=$(strip "$W/bogus.err")
ev=()
s=PASS
if printf '%s' "$e" | grep -qF -- "$BOGUS"; then ev+=("names the flag"); else ev+=("does not name the flag"); s=WARN; fi
if mentions_help "$W/bogus.err"; then ev+=("gives a fix"); else ev+=("no fix"); s=WARN; fi
printf '%s' "$e" | grep -qE 'https?://' && ev+=("URL") || ev+=("no URL")
printf '%s' "$e" | grep -qE '\b[A-Z]{1,4}[-_]?[0-9]{2,}\b|\bcode[ :=]' && ev+=("error code") || ev+=("no error code")
[ -z "$e" ] && { s=FAIL; ev=("nothing on stderr"); }
report "$s" 12F-10 "unknown flag: ${ev[*]} (missing arg and bad value not probed)"

# Piped list output checks need the safe command.
SOUT="$W/safe.out"
[ -z "$SAFE_WHY" ] && [ ! -s "$SOUT" ] && SAFE_WHY="safe command printed nothing on stdout"
if [ -z "$SAFE_WHY" ]; then
  # 12F-17
  if LC_ALL=C grep -qE '│|┌|─|┼|└|┬|╭|║|═|\+-{3,}' "$SOUT"; then report FAIL 12F-17 "box-drawing characters in piped output"
  elif ran safe_pty60 && [ "$(strip "$W/safe_pty60.out" | awk 'length > 60 {n++} END {print n + 0}')" -gt 0 ]; then
    report WARN 12F-17 "no borders; on a 60-column pty $(strip "$W/safe_pty60.out" | awk 'length > 60 {n++} END {print n + 0}') lines exceed 60"
  else report PASS 12F-17 "no borders${PTYKIND:+, fits a 60-column pty}"
  fi
else report SKIP 12F-17 "$SAFE_WHY"
fi

# 12F-18 to 12F-21: documented in list help
for spec in '12F-18 --columns' '12F-19 --no-truncate' '12F-20 --no-headers'; do
  id=${spec%% *} fl=${spec#* }
  if [ ! -s "$W/list.help" ]; then report SKIP "$id" "n/a: no list-type command found"
  elif list_has "$fl\b"; then report PASS "$id" "$fl documented in list help (effect not run)"
  else report WARN "$id" "no $fl in list help"
  fi
done
if [ ! -s "$W/list.help" ]; then report SKIP 12F-21 "n/a: no list-type command found"
else
  ev=()
  list_has '--filter\b' && ev+=("filter: yes,") || ev+=("filter: no,")
  list_has '--sort\b' && ev+=("sort: yes") || ev+=("sort: no")
  if list_has '--filter\b' && list_has '--sort\b'; then report PASS 12F-21 "${ev[*]}"; else report WARN 12F-21 "${ev[*]}"; fi
fi

# 12F-22
if [ "$COARSE" = 1 ]; then report SKIP 12F-22 "only whole-second timing available (no bash 5, GNU date or perl)"
elif [ "$TM" -gt 2000 ]; then report FAIL 12F-22 "--help ${TH} ms, --version ${TV} ms (over 2 s)"
elif [ "$TM" -gt 500 ]; then report WARN 12F-22 "--help ${TH} ms, --version ${TV} ms (over 500 ms)"
else report PASS 12F-22 "--help ${TH} ms, --version ${TV} ms (median of 3)"
fi

# 12F-26
colon=$(grep -c ':' "$W/all.names")
if [ ! -s "$W/all.names" ]; then report SKIP 12F-26 "n/a: no subcommands"
elif [ "$colon" -gt 0 ] && [ "$NG" -gt 0 ]; then report WARN 12F-26 "$colon colon-separated names next to space-nested groups"
else report PASS 12F-26 "one separator ($([ "$colon" -gt 0 ] && echo colons || echo spaces))"
fi

echo "# POSIX Utility Syntax Guidelines"
if [ "${#NAME}" -ge 2 ] && [ "${#NAME}" -le 9 ]; then report PASS POSIX-01 "'$NAME' is ${#NAME} characters"
else report WARN POSIX-01 "'$NAME' is ${#NAME} characters (advisory, 2-9)"
fi
if printf '%s' "$NAME" | grep -qE '^[a-z0-9]+$'; then report PASS POSIX-02 "'$NAME' lowercase letters and digits"
else report WARN POSIX-02 "'$NAME' has other characters (advisory; clig allows dashes)"
fi
report SKIP POSIX-10 "needs 'cmd -- --version' as an operand; operands may execute, not run"

echo "# GNU Coding Standards"
# GNU-03
report "${ARG02[0]}" GNU-03 "${ARG02[1]}"

# GNU-05
p=()
[ "$(rc help)" = 0 ] || p+=("--help exit $(rc help)")
[ "$(rc ver)" = 0 ] || p+=("--version exit $(rc ver)")
if [ "${#p[@]}" -gt 0 ]; then report FAIL GNU-05 "${p[*]}"; else report PASS GNU-05 "--help and --version accepted"; fi

# GNU-06
if [ "$(rc ver)" = 0 ] && [ -s "$W/ver.out" ] && [ ! -s "$W/ver.err" ]; then report PASS GNU-06 "exit 0, stdout: $(firstline "$W/ver.out")"
else report FAIL GNU-06 "exit $(rc ver), stdout $(nlines "$W/ver.out") lines, stderr $(nlines "$W/ver.err") lines"
fi

# GNU-07
if [ "$(rc ver_extra)" = 0 ] && same "$(txt ver_extra)" "$(txt ver)"; then report PASS GNU-07 "--version ignores later arguments"
else report FAIL GNU-07 "'--version $BOGUS bogus-operand' exit $(rc ver_extra): $(firstline "$(txt ver_extra)")"
fi

# GNU-08
L1=$(strip "$W/ver.out" | head -1)
if printf '%s' "${L1##* }" | grep -qE '^v?[0-9]+(\.[0-9]+)*'; then report PASS GNU-08 "line 1: $L1"
else report FAIL GNU-08 "version is not after the last space of line 1: '$(printf '%s' "$L1" | cut -c1-60)'"
fi

# GNU-09
if ! ran ver_link; then report SKIP GNU-09 "prefix arguments given; symlink test n/a"
elif [ "$(strip "$W/ver_link.out" | head -1)" = "$L1" ]; then report PASS GNU-09 "line 1 unchanged when run as 'othername'"
else report FAIL GNU-09 "line 1 follows argv[0]: '$(strip "$W/ver_link.out" | head -1 | cut -c1-60)'"
fi

# GNU-10
if printf '%s' "$L1" | grep -qE '^[^ ]+ \([^)]+\) [^ ]+'; then report PASS GNU-10 "'name (package) version' form"
else report SKIP GNU-10 "n/a unless part of a larger package; line 1 is '$(printf '%s' "$L1" | cut -c1-50)'"
fi

# GNU-12 to GNU-15
VER=$(strip "$W/ver.out")
if printf '%s\n' "$VER" | tail -n +2 | grep -qE 'Copyright (\([Cc]\)|©) ?[0-9]{4}'; then report PASS GNU-12 "copyright line after line 1"
else report WARN GNU-12 "no 'Copyright (C) YEAR' line in --version"
fi
if ! printf '%s' "$VER" | grep -q Copyright; then report SKIP GNU-13 "n/a: no Copyright line"
elif strip "$W/ver_de.out" | grep -q Copyright; then report PASS GNU-13 "'Copyright' kept under LANG=de_DE.UTF-8"
else report FAIL GNU-13 "'Copyright' translated or lost under LANG=de_DE.UTF-8"
fi
if printf '%s' "$VER" | grep -qiE 'licen[cs]e.*(GPL|MIT|BSD|Apache|MPL|ISC|LGPL|AGPL|EPL)|(GPL|MIT|BSD|Apache|MPL|ISC|EPL)[^ ]* licen[cs]e'; then report PASS GNU-14 "licence named"
else report WARN GNU-14 "no licence line in --version"
fi
if printf '%s' "$VER" | grep -qi 'free software' && printf '%s' "$VER" | grep -qiE 'no warranty'; then report PASS GNU-15 "free-software and NO WARRANTY text"
else report WARN GNU-15 "no free-software / NO WARRANTY text (free-software projects only)"
fi

# GNU-17
if [ "$(rc help)" = 0 ] && [ -s "$W/help.out" ] && [ ! -s "$W/help.err" ]; then
  report PASS GNU-17 "exit 0, stdout only, starts '$(firstline "$W/help.out" | cut -c1-30)'"
else report FAIL GNU-17 "exit $(rc help), stdout $(nlines "$W/help.out") lines, stderr $(nlines "$W/help.err") lines"
fi

# GNU-18
if [ "$(rc help_extra)" = 0 ] && [ ! -s "$W/help_extra.err" ] && [ -s "$W/help_extra.out" ]; then report PASS GNU-18 "--help ignores later arguments"
else report FAIL GNU-18 "'--help $BOGUS bogus-operand' exit $(rc help_extra): $(firstline "$(txt help_extra)")"
fi

# GNU-19 and GNU-20
TAIL=$(printf '%s\n' "$ALLROOT" | grep . | tail -8)
if printf '%s' "$TAIL" | grep -qiE 'report bugs|issues|https?://|[A-Za-z0-9._-]+@[A-Za-z0-9.-]+\.[a-z]{2,}'; then report PASS GNU-19 "bug-report path at the end of help"
else report WARN GNU-19 "no bug-report address or URL in the last lines of help"
fi
if printf '%s' "$TAIL" | grep -qiE 'home ?page:? *<?https?://'; then report PASS GNU-20 "home page line at the end of help"
else report WARN GNU-20 "no 'home page: URL' line at the end of help"
fi

# GNU-22
if [ ! -s "$W/qs.pages" ]; then report SKIP GNU-22 "n/a: no option row lists --quiet or --silent"
else
  ev=()
  s=PASS
  while IFS=$'\t' read -r label other r; do
    if [ "$other" = both ]; then ev+=("'$label' lists both")
    elif [ "$(rc "$r")" = 0 ]; then ev+=("'$label $other --help' accepted")
    else ev+=("'$label' lists one; '$other --help' exit $(rc "$r")"); s=WARN
    fi
  done <"$W/qs.pages"
  report "$s" GNU-22 "${ev[*]}"
fi

echo "# GitHub CLI Primer"
# GHP-08
EXTCOL="$ESC\[([0-9;]*;)?[34]8;[25](;[0-9;]*)?m"
BRIGHT="$ESC\[([0-9;]*;)?(9[0-7]|10[0-7])(;[0-9;]*)?m"
if [ -z "$PTYKIND" ]; then report SKIP GHP-08 "no script(1) for a pseudo-terminal"
else
  f=("$W/pty_help.out")
  ran safe_pty && f+=("$W/safe_pty.out")
  if LC_ALL=C grep -qE "$EXTCOL" "${f[@]}"; then report FAIL GHP-08 "256-colour or truecolour SGR codes on a TTY"
  elif LC_ALL=C grep -qE "$BRIGHT" "${f[@]}"; then report WARN GHP-08 "bright (9x/10x) SGR codes on a TTY: allowed, less reliable"
  elif has_sgr_colour "${f[@]}"; then report PASS GHP-08 "basic 8 colours only"
  else report PASS GHP-08 "no colour on a TTY"
  fi
fi

# GHP-10
if [ -z "$PTYKIND" ]; then report SKIP GHP-10 "no script(1) for a pseudo-terminal"
else
  a=pty_help b=pty_help_nc
  ran safe_pty && { a=safe_pty b=safe_pty_nc; }
  if ! has_sgr_colour "$W/$a.out"; then report PASS GHP-10 "no colour on a TTY to carry meaning"
  elif cmp -s <(strip "$W/$a.out" | tr -s '[:space:]' '\n' | sort -u) <(strip "$W/$b.out" | tr -s '[:space:]' '\n' | sort -u); then
    report PASS GHP-10 "stripped TTY output has the same words as NO_COLOR output"
  else report WARN GHP-10 "stripped TTY output and NO_COLOR output differ in words (review)"
  fi
fi

if [ -n "$SAFE_WHY" ]; then
  for id in GHP-17 GHP-18 GHP-19 GHP-20 GHP-21; do report SKIP "$id" "$SAFE_WHY"; done
else
  # GHP-17
  if ran safe_pty && has_sgr_colour "$W/safe_pty.out"; then
    if cmp -s <(strip "$W/safe_pty.out" | tr -s '[:space:]' '\n' | sort -u) <(strip "$SOUT" | tr -s '[:space:]' '\n' | sort -u); then
      report PASS GHP-17 "piped output keeps every word the coloured TTY output shows"
    else report WARN GHP-17 "piped and TTY words differ; check that state is spelled out"
    fi
  else report PASS GHP-17 "no colour on a TTY, so no state carried by colour"
  fi
  # GHP-18
  if LC_ALL=C grep -q $'\t' "$SOUT"; then report PASS GHP-18 "tab-separated fields"
  elif strip "$SOUT" | grep -qE '[^ ]  +[^ ]'; then report WARN GHP-18 "fields separated by runs of spaces, not tabs"
  else report PASS GHP-18 "single-column output"
  fi
  # GHP-19
  if LC_ALL=C grep -q '…' "$W/safe_c20.out"; then report FAIL GHP-19 "COLUMNS=20 piped output has '…'"
  elif ! same "$W/safe_c20.out" "$W/safe_c200.out"; then report FAIL GHP-19 "piped output changes with COLUMNS (20 vs 200)"
  else report PASS GHP-19 "piped output independent of COLUMNS"
  fi
  # GHP-20
  if strip "$SOUT" | grep -qiE '\b[0-9]+ (second|minute|hour|day|week|month|year)s? ago\b|\byesterday\b'; then report FAIL GHP-20 "relative dates in piped output"
  elif strip "$SOUT" | grep -qE '\b(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) [0-9]{1,2}\b|\b[0-9]{1,2}/[0-9]{1,2}/[0-9]{2,4}\b'; then
    report WARN GHP-20 "non-ISO dates in piped output"
  else report PASS GHP-20 "no relative or non-ISO dates"
  fi
  # GHP-21
  P1=$(firstline "$SOUT")
  if printf '%s' "$P1" | grep -qE '^[A-Z][A-Z _]{2,}([[:space:]]+[A-Z][A-Z _]+)+$'; then report WARN GHP-21 "first piped line is a header: '$P1' (12F-20 keeps headers; see Conflicts)"
  else report PASS GHP-21 "first piped line is data: '$(printf '%s' "$P1" | cut -c1-50)'"
  fi
fi

printf 'SUMMARY pass=%d fail=%d warn=%d skip=%d\n' "$NP" "$NF" "$NW" "$NS"
[ "$NF" = 0 ]
