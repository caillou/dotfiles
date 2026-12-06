#!/usr/bin/env bats
#
# Notifications: run_after_58-notifications clears bit 25 ("Allow
# notifications") of Maccy's entry in usernoted's preferences, restarts what
# caches it, reads it back, and leaves every other app and bit alone.
#
# Nothing here touches this Mac. usernoted's domain is a binary plist in the
# test's tree, built with the system python from flags read off a macOS 27
# Mac. `defaults` is a stub whose export copies that file and whose import
# replaces it (or, while STUBBORN exists, is accepted and dropped, as a macOS
# that does not keep the change would; while READONLY exists it fails);
# `killall` only logs.

setup() {
  load helpers
  isolate_home
  chezmoi_config true false false

  export DOTFILES_STATE="$BATS_TEST_TMPDIR/state"
  export DOTFILES_USERNOTED="$BATS_TEST_TMPDIR/usernoted/group.com.apple.usernoted"
  export REFUSE="$BATS_TEST_TMPDIR/refuse"     # exists while macOS refuses the read
  export STUBBORN="$BATS_TEST_TMPDIR/stubborn" # exists while macOS drops the write
  export READONLY="$BATS_TEST_TMPDIR/readonly" # exists while macOS refuses the write
  mkdir -p "$DOTFILES_STATE" "${DOTFILES_USERNOTED%/*}"
  PLIST="$DOTFILES_USERNOTED.plist"
  BACKUP="$DOTFILES_STATE/usernoted-before-notifications.plist"

  SCRIPT="$REPO_ROOT/.chezmoiscripts/run_after_58-notifications.sh.tmpl"
  LOG="$BATS_TEST_TMPDIR/commands.log"
  : >"$LOG"

  stub defaults "$LOG" <<'EOF'
case "$1" in
export)
  if [ -e "$REFUSE" ] || [ ! -f "$2.plist" ]; then
    echo "Domain $2 does not exist" >&2
    exit 1
  fi
  cp "$2.plist" "$3"
  ;;
import)
  if [ -e "$READONLY" ]; then
    echo "Could not write domain $2; exiting" >&2
    exit 1
  fi
  [ -e "$STUBBORN" ] || cp "$3" "$2.plist"
  ;;
*)
  echo "unexpected: defaults $*" >&2
  exit 64
  ;;
esac
EOF
  stub killall "$LOG" </dev/null
  export DOTFILES_DEFAULTS="$STUB_BIN/defaults"
  export DOTFILES_KILLALL="$STUB_BIN/killall"
}

ALLOW=33554432 # bit 25
MACCY_ON=310386702
WHATSAPP_OFF=278929422
MAIL_ON=310386702

# domain [<bundle-id> <flags>]... -> writes usernoted's domain with those apps
domain() {
  /usr/bin/python3 -I - "$PLIST" "$@" <<'PY'
import plistlib
import sys

path, pairs = sys.argv[1], sys.argv[2:]
apps = [
    {
        "bundle-id": pairs[i],
        "flags": int(pairs[i + 1]),
        "auth": 7,
        "path": "/Applications/%s.app" % pairs[i],
    }
    for i in range(0, len(pairs), 2)
]
with open(path, "wb") as handle:
    plistlib.dump({"apps": apps, "dnd_prefs": b"\x00\x01"}, handle, fmt=plistlib.FMT_BINARY)
PY
}

# flags_of <bundle-id> [plist] -> the stored flags
flags_of() {
  /usr/bin/python3 -I - "${2:-$PLIST}" "$1" <<'PY'
import plistlib
import sys

with open(sys.argv[1], "rb") as handle:
    domain = plistlib.load(handle)
print(next(e["flags"] for e in domain["apps"] if e["bundle-id"] == sys.argv[2]))
PY
}

notifications() {
  local script="$BATS_TEST_TMPDIR/notifications.sh"
  render --file "$SCRIPT" >"$script"
  run sh "$script"
}

says() { [[ "$output" == *"$1"* ]]; }
ran() { grep -qF "$1" "$LOG"; }
lines_said() { printf '%s\n' "$output" | grep -c '^notifications: ' || true; }

@test "Maccy's allow bit is cleared, the daemons restarted, and nothing else changed" {
  domain com.apple.mail "$MAIL_ON" org.p0deje.Maccy "$MACCY_ON" net.whatsapp.WhatsApp "$WHATSAPP_OFF"
  notifications
  [ "$status" -eq 0 ]
  [ "$(flags_of org.p0deje.Maccy)" -eq $((MACCY_ON - ALLOW)) ]
  [ "$(flags_of com.apple.mail)" -eq "$MAIL_ON" ]
  [ "$(flags_of net.whatsapp.WhatsApp)" -eq "$WHATSAPP_OFF" ]
  ran 'defaults import'
  ran 'killall cfprefsd usernoted NotificationCenter'
  [ "$(lines_said)" -eq 1 ]
  says 'turned off for org.p0deje.Maccy'
}

@test "the rest of the domain survives the round trip" {
  domain org.p0deje.Maccy "$MACCY_ON"
  notifications
  [ "$status" -eq 0 ]
  /usr/bin/python3 -I - "$PLIST" <<'PY'
import plistlib
import sys

with open(sys.argv[1], "rb") as handle:
    domain = plistlib.load(handle)
assert domain["dnd_prefs"] == b"\x00\x01", domain
entry = domain["apps"][0]
assert entry["auth"] == 7 and entry["path"] == "/Applications/org.p0deje.Maccy.app", entry
PY
}

@test "the first write keeps the domain as it was, and only the first" {
  domain org.p0deje.Maccy "$MACCY_ON"
  notifications
  [ "$status" -eq 0 ]
  [ "$(flags_of org.p0deje.Maccy "$BACKUP")" -eq "$MACCY_ON" ]
  # Maccy turned back on by hand; the next apply writes again, the copy stays.
  domain org.p0deje.Maccy "$MACCY_ON" com.apple.mail "$MAIL_ON"
  notifications
  [ "$status" -eq 0 ]
  [ "$(flags_of org.p0deje.Maccy)" -eq $((MACCY_ON - ALLOW)) ]
  run flags_of com.apple.mail "$BACKUP"
  [ "$status" -ne 0 ]
}

@test "a settled Mac is not written, not restarted, and hears nothing" {
  domain org.p0deje.Maccy $((MACCY_ON - ALLOW)) com.apple.mail "$MAIL_ON"
  notifications
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  ! ran 'defaults import'
  ! ran 'killall'
  [ ! -e "$BACKUP" ]
}

@test "the change written once is settled on the next run" {
  domain org.p0deje.Maccy "$MACCY_ON"
  notifications
  [ "$status" -eq 0 ]
  : >"$LOG"
  notifications
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  ! ran 'defaults import'
  ! ran 'killall'
}

@test "an app that never asked to notify gets a hint and no write" {
  domain com.apple.mail "$MAIL_ON"
  notifications
  [ "$status" -eq 0 ]
  [ "$(lines_said)" -eq 1 ]
  says 'org.p0deje.Maccy has not asked to notify yet'
  says 'chezmoi apply'
  ! ran 'defaults import'
  ! ran 'killall'
  [ "$(flags_of com.apple.mail)" -eq "$MAIL_ON" ]
}

@test "without a system python the switches are skipped in one line" {
  export DOTFILES_PYTHON="$BATS_TEST_TMPDIR/no-python3"
  domain org.p0deje.Maccy "$MACCY_ON"
  notifications
  [ "$status" -eq 0 ]
  [ "$(lines_said)" -eq 1 ]
  says 'no '"$DOTFILES_PYTHON"', skipping'
  [ ! -s "$LOG" ]
}

@test "a read macOS refuses is one line and the apply goes on" {
  domain org.p0deje.Maccy "$MACCY_ON"
  : >"$REFUSE"
  notifications
  [ "$status" -eq 0 ]
  [ "$(lines_said)" -eq 1 ]
  says 'refused'
  says 'Full Disk Access'
  ! ran 'defaults import'
  ! ran 'killall'
  [ "$(flags_of org.p0deje.Maccy)" -eq "$MACCY_ON" ]
}

@test "a write macOS refuses is one line, no restart, and the apply goes on" {
  domain org.p0deje.Maccy "$MACCY_ON"
  : >"$READONLY"
  notifications
  [ "$status" -eq 0 ]
  [ "$(lines_said)" -eq 1 ]
  says 'refused'
  ! ran 'killall'
  [ "$(flags_of org.p0deje.Maccy)" -eq "$MACCY_ON" ]
}

@test "a Mac without usernoted's preferences is one line and the apply goes on" {
  notifications
  [ "$status" -eq 0 ]
  [ "$(lines_said)" -eq 1 ]
  says 'no usernoted preferences'
  [ ! -s "$LOG" ]
}

@test "a change macOS does not keep is reported after the restart" {
  domain org.p0deje.Maccy "$MACCY_ON"
  : >"$STUBBORN"
  notifications
  [ "$status" -eq 0 ]
  ran 'killall cfprefsd usernoted NotificationCenter'
  [ "$(lines_said)" -eq 1 ]
  says 'macOS did not keep notifications off for org.p0deje.Maccy'
}
