#!/usr/bin/env bats
#
# Maccy: the settings run_after_57-maccy writes (the ⌃⌥V shortcut, paste on
# select, fuzzy search, 999 items, text/RTF/HTML only), and the one restart
# that makes a running Maccy pick them up.
#
# Nothing here touches this Mac. HOME is temporary, so Maccy's container is a
# folder the test creates; Applications is a folder the test fills in.
# `defaults` is a stub over a directory of key files that logs every write;
# it stores each value the way `defaults read` prints it, an array in the old
# plist form and a bool as 1 or 0.
# Whether Maccy runs is a file: `pgrep` answers from it, `osascript`'s quit
# removes it unless the test makes Maccy refuse, and `open` creates it.

setup() {
  load helpers
  isolate_home
  chezmoi_config true false false

  export DOTFILES_STATE="$BATS_TEST_TMPDIR/state"
  export DOTFILES_APPLICATIONS="$BATS_TEST_TMPDIR/Applications"
  export DEFAULTS_STORE="$BATS_TEST_TMPDIR/defaults"
  export DEFAULTS_LOG="$BATS_TEST_TMPDIR/defaults.log"
  export DEFAULTS_REFUSE="$BATS_TEST_TMPDIR/defaults-refuse" # exists while macOS refuses the write
  export RUNNING="$BATS_TEST_TMPDIR/maccy-running"  # exists while Maccy runs
  export STUBBORN="$BATS_TEST_TMPDIR/maccy-stubborn" # exists while quit fails
  export CONTAINER="$HOME/Library/Containers/org.p0deje.Maccy"
  mkdir -p "$DOTFILES_STATE" "$DOTFILES_APPLICATIONS" "$DEFAULTS_STORE"

  SCRIPT="$REPO_ROOT/.chezmoiscripts/run_after_57-maccy.sh.tmpl"
  LOG="$BATS_TEST_TMPDIR/commands.log"
  : >"$LOG" "$DEFAULTS_LOG"

  stub defaults <<'EOF'
key="$DEFAULTS_STORE/$2.$3"
case "$1" in
read)
  [ -f "$key" ] || {
    echo "The domain/default pair of ($2, $3) does not exist" >&2
    exit 1
  }
  cat "$key"
  ;;
write)
  if [ -e "$DEFAULTS_REFUSE" ]; then
    echo "Could not write domain $2; exiting" >&2
    exit 1
  fi
  domain="$2" name="$3" type="$4"
  shift 4
  printf '%s %s %s %s\n' "$domain" "$name" "$type" "$*" >>"$DEFAULTS_LOG"
  case "$type" in
  -array)
    {
      echo "("
      i=0
      for item in "$@"; do
        i=$((i + 1))
        sep=,
        [ "$i" -eq "$#" ] && sep=
        printf '    "%s"%s\n' "$item" "$sep"
      done
      echo ")"
    } >"$key"
    ;;
  -bool)
    case "$1" in
    true | yes | 1) echo 1 ;;
    *) echo 0 ;;
    esac >"$key"
    ;;
  *) printf '%s\n' "$1" >"$key" ;;
  esac
  ;;
*)
  echo "unexpected: defaults $*" >&2
  exit 64
  ;;
esac
EOF
  # A Maccy that runs has its container: the system creates it at launch.
  stub pgrep "$LOG" <<'EOF'
[ -e "$RUNNING" ] || exit 1
mkdir -p "$CONTAINER"
echo 4242
EOF
  stub osascript "$LOG" <<'EOF'
[ -e "$STUBBORN" ] || rm -f "$RUNNING"
EOF
  stub open "$LOG" <<'EOF'
: >"$RUNNING"
EOF
  export DOTFILES_PGREP="$STUB_BIN/pgrep"
  export DOTFILES_OSASCRIPT="$STUB_BIN/osascript"
  export DOTFILES_OPEN="$STUB_BIN/open"
}

# ⌃⌥V as Maccy's recorder stores it, read off the managed Mac.
SHORTCUT='{"carbonKeyCode":9,"carbonModifiers":6144}'

maccy() {
  local script="$BATS_TEST_TMPDIR/maccy.sh"
  render --file "$SCRIPT" >"$script"
  run sh "$script"
}

installed() {
  mkdir -p "$DOTFILES_APPLICATIONS/Maccy.app/Contents/MacOS"
}

has_run() {
  mkdir -p "$CONTAINER/Data/Library/Preferences"
}

running() {
  : >"$RUNNING"
}

# preset <key> <value as `defaults read` prints it>
preset() {
  printf '%s\n' "$2" >"$DEFAULTS_STORE/org.p0deje.Maccy.$1"
}

# The m5's settings as `defaults read` prints them; the types in another
# order than the script lists them, as Maccy may keep its set.
settled() {
  preset KeyboardShortcuts_popup "$SHORTCUT"
  preset historySize 999
  preset pasteByDefault 1
  preset searchMode fuzzy
  preset enabledPasteboardTypes '(
    "public.utf8-plain-text",
    "public.rtf",
    "public.html"
)'
}

says() { [[ "$output" == *"$1"* ]]; }
ran() { grep -qF "$1" "$LOG"; }
wrote() { grep -qxF "org.p0deje.Maccy KeyboardShortcuts_popup -string $SHORTCUT" "$DEFAULTS_LOG"; }
wrote_all() {
  wrote
  grep -qxF 'org.p0deje.Maccy historySize -int 999' "$DEFAULTS_LOG"
  grep -qxF 'org.p0deje.Maccy pasteByDefault -bool true' "$DEFAULTS_LOG"
  grep -qxF 'org.p0deje.Maccy searchMode -string fuzzy' "$DEFAULTS_LOG"
  grep -qxF 'org.p0deje.Maccy enabledPasteboardTypes -array public.rtf public.html public.utf8-plain-text' "$DEFAULTS_LOG"
  [ "$(wc -l <"$DEFAULTS_LOG")" -eq 5 ]
}
quits() { grep -c 'osascript' "$LOG" || true; }
opens() { grep -c '^open ' "$LOG" || true; }
wrote_nothing() { [ ! -s "$DEFAULTS_LOG" ]; }

@test "without Maccy nothing is run, written or said" {
  maccy
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  wrote_nothing
  [ ! -s "$LOG" ]
}

@test "a Maccy that has never run gets no write, and is told to run once" {
  installed
  maccy
  [ "$status" -eq 0 ]
  wrote_nothing
  says 'has not run yet'
  says 'chezmoi apply'
}

@test "a Maccy the agent just launched is waited for, then set and restarted" {
  installed
  running
  maccy
  [ "$status" -eq 0 ]
  wrote_all
  ran 'osascript -e tell application "Maccy" to quit'
  ran 'open -g -a Maccy'
  says 'Maccy restarted'
}

@test "a stopped Maccy gets all its settings and stays stopped" {
  installed
  has_run
  maccy
  [ "$status" -eq 0 ]
  wrote_all
  ! ran 'osascript'
  ! ran 'open'
  says 'apply when Maccy starts'
}

@test "a running Maccy with another shortcut is set, quit, then opened again" {
  installed
  has_run
  running
  settled
  preset KeyboardShortcuts_popup '{"carbonKeyCode":8,"carbonModifiers":768}'
  maccy
  [ "$status" -eq 0 ]
  wrote
  [ "$(wc -l <"$DEFAULTS_LOG")" -eq 1 ]
  [ "$(grep -n 'osascript' "$LOG" | head -n 1 | cut -d : -f 1)" -lt "$(grep -n '^open ' "$LOG" | cut -d : -f 1)" ]
  [ -e "$RUNNING" ]
  says 'settings written and Maccy restarted'
}

@test "a Maccy that already has the m5's settings is left alone, quietly" {
  installed
  has_run
  running
  settled
  maccy
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  wrote_nothing
  ! ran 'osascript'
  ! ran 'open'
}

@test "a Maccy that does not quit is reported and not opened twice" {
  installed
  has_run
  running
  : >"$STUBBORN"
  maccy
  [ "$status" -eq 0 ]
  wrote
  ! ran 'open'
  says 'did not quit'
}

@test "a write macOS refuses is reported in one line and the apply goes on" {
  installed
  has_run
  running
  : >"$DEFAULTS_REFUSE"
  maccy
  [ "$status" -eq 0 ]
  wrote_nothing
  ! ran 'osascript'
  ! ran 'open'
  [ "$(printf '%s\n' "$output" | grep -c '^maccy: ')" -eq 1 ]
  says 'refused the write'
  says 'chezmoi apply'
}

@test "a running Maccy with several differing settings is restarted once" {
  installed
  has_run
  running
  maccy
  [ "$status" -eq 0 ]
  wrote_all
  [ "$(quits)" -eq 1 ]
  [ "$(opens)" -eq 1 ]
  [ "$(printf '%s\n' "$output" | grep -c '^maccy: ')" -eq 1 ]
}

@test "one differing setting is written alone and restarts Maccy once" {
  installed
  has_run
  running
  settled
  preset enabledPasteboardTypes '(
    "public.rtf",
    "public.file-url",
    "public.jpeg",
    "public.html",
    "public.png",
    "public.heic",
    "public.tiff",
    "public.utf8-plain-text"
)'
  maccy
  [ "$status" -eq 0 ]
  grep -qxF 'org.p0deje.Maccy enabledPasteboardTypes -array public.rtf public.html public.utf8-plain-text' "$DEFAULTS_LOG"
  [ "$(wc -l <"$DEFAULTS_LOG")" -eq 1 ]
  [ "$(quits)" -eq 1 ]
  [ "$(opens)" -eq 1 ]
  says 'settings written and Maccy restarted'
}

@test "a setting stored as false is turned on" {
  installed
  has_run
  settled
  preset pasteByDefault 0
  maccy
  [ "$status" -eq 0 ]
  grep -qxF 'org.p0deje.Maccy pasteByDefault -bool true' "$DEFAULTS_LOG"
  [ "$(wc -l <"$DEFAULTS_LOG")" -eq 1 ]
  says 'apply when Maccy starts'
}

@test "the settings written once are settled on the next run" {
  installed
  has_run
  running
  maccy
  [ "$status" -eq 0 ]
  : >"$DEFAULTS_LOG"; : >"$LOG"
  maccy
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  wrote_nothing
  ! ran 'osascript'
}
