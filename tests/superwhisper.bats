#!/usr/bin/env bats
#
# superwhisper: the quarantine flag, the model download, the settings
# run_after_54-superwhisper writes before the first launch, and the restart
# that only a real change costs.
#
# Nothing here touches this Mac. HOME is temporary, so the mode and settings
# files are the test's; Applications is a folder the test fills in. `defaults`
# is a stub over a directory of key files that logs every write and delete.
# Whether superwhisper runs is a file: `pgrep` answers from it, `osascript`'s
# quit removes it unless the test makes the app refuse, and `open` creates it.
# `xattr` answers from a list of attributes, `curl` writes a small fake model,
# and the data file's model is overridden to match it.

setup() {
  load helpers
  isolate_home
  chezmoi_config false false false

  export DOTFILES_STATE="$BATS_TEST_TMPDIR/state"
  export DOTFILES_APPLICATIONS="$BATS_TEST_TMPDIR/Applications"
  export DEFAULTS_STORE="$BATS_TEST_TMPDIR/defaults"
  export DEFAULTS_LOG="$BATS_TEST_TMPDIR/defaults.log"
  export RUNNING="$BATS_TEST_TMPDIR/superwhisper-running"   # exists while it runs
  export STUBBORN="$BATS_TEST_TMPDIR/superwhisper-stubborn" # exists while quit fails
  export ATTRS="$BATS_TEST_TMPDIR/attributes"               # one attribute per line
  export CURL_FAILS="$BATS_TEST_TMPDIR/curl-fails"          # exists while curl fails
  mkdir -p "$DOTFILES_STATE" "$DOTFILES_APPLICATIONS" "$DEFAULTS_STORE"

  SCRIPT="$REPO_ROOT/.chezmoiscripts/run_after_54-superwhisper.sh.tmpl"
  LOG="$BATS_TEST_TMPDIR/commands.log"
  FILES="$HOME/superwhisper"
  VOICE="$FILES/modes/voice.json"
  SETTINGS="$FILES/settings/settings.json"
  MODEL="$HOME/Library/Application Support/superwhisper/ggml-large-v3-turbo.bin"
  : >"$LOG" "$DEFAULTS_LOG" "$ATTRS"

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
  printf '%s %s %s %s\n' "$2" "$3" "$4" "$5" >>"$DEFAULTS_LOG"
  value="$5"
  # `defaults read` prints a boolean as 1 or 0.
  if [ "$4" = -bool ]; then
    case "$5" in true | yes | 1) value=1 ;; *) value=0 ;; esac
  fi
  printf '%s\n' "$value" >"$key"
  ;;
delete)
  printf 'delete %s %s\n' "$2" "$3" >>"$DEFAULTS_LOG"
  rm "$key"
  ;;
*)
  echo "unexpected: defaults $*" >&2
  exit 64
  ;;
esac
EOF
  stub pgrep "$LOG" <<'EOF'
[ -e "$RUNNING" ] || exit 1
echo 4242
EOF
  stub osascript "$LOG" <<'EOF'
[ -e "$STUBBORN" ] || rm -f "$RUNNING"
EOF
  stub open "$LOG" <<'EOF'
: >"$RUNNING"
EOF
  stub xattr "$LOG" <<'EOF'
case "$1 $2" in
"-p "*) grep -qxF "$2" "$ATTRS"; exit $? ;;
"-dr com.apple.quarantine") grep -vxF com.apple.quarantine "$ATTRS" >"$ATTRS.new" || true; mv "$ATTRS.new" "$ATTRS" ;;
*) exit 99 ;;
esac
EOF
  stub sudo "$LOG" <<'EOF'
exec "$@"
EOF
  # curl ... -o <file> <url>: writes the fake model, or a part of it and fails.
  stub curl "$LOG" <<'EOF'
while [ "$#" -gt 1 ]; do
  [ "$1" = -o ] && out="$2"
  shift
done
if [ -e "$CURL_FAILS" ]; then
  printf 'fake' >"$out"
  exit 56
fi
printf 'fake model\n' >"$out"
EOF
  stub uuidgen <<'EOF'
echo 00000000-1111-2222-3333-444444444444
EOF
  export DOTFILES_PGREP="$STUB_BIN/pgrep"
  export DOTFILES_OSASCRIPT="$STUB_BIN/osascript"
  export DOTFILES_OPEN="$STUB_BIN/open"
  export DOTFILES_XATTR="$STUB_BIN/xattr"
  export DOTFILES_CURL="$STUB_BIN/curl"
  export DOTFILES_UUIDGEN="$STUB_BIN/uuidgen"
}

# The model the curl stub writes, as the data file would describe it, and a
# fixed word list, so adding a word to the repo does not touch the tests.
FAKE_MODEL="{\"superwhisper\":{\"vocabulary\":[\"chezmoi\",\"Karabiner\"],\"replacements\":[{\"original\":\"shimwa\",\"with\":\"chezmoi\"}],\"model\":{\"bytes\":11,\"sha256\":\"$(printf 'fake model\n' | shasum -a 256 | cut -d ' ' -f 1)\"}}}"

# F19, as superwhisper's recorder stores it.
F19='{"modifierKeyCodes":[],"mouseButtonNumbers":[],"carbonModifiers":0,"carbonKeyCode":80}'

superwhisper() {
  local script="$BATS_TEST_TMPDIR/superwhisper.sh"
  render --file "$SCRIPT" --override-data "$FAKE_MODEL" >"$script"
  run sh "$script"
}

# installed -> the bundle and the model, so a test is about the settings
installed() {
  mkdir -p "$DOTFILES_APPLICATIONS/superwhisper.app/Contents/MacOS" "${MODEL%/*}"
  printf 'model\n' >"$MODEL"
}

running() {
  : >"$RUNNING"
}

# preset <key> <value as `defaults read` prints it>
preset() {
  printf '%s\n' "$2" >"$DEFAULTS_STORE/com.superduper.superwhisper.$1"
}

# settled -> every value the script owns is already there, as on the Mac
# superwhisper was configured on by hand
settled() {
  preset KeyboardShortcuts_toggleRecording "$F19"
  preset soundEffectTheme simple
  preset defaultPlaybackBehavior keepPlaying
  preset activeModeKey voice
  preset lastSelectedModeKey voice
  preset completedOnboarding 1
  preset hasLaunchedBefore 1
  preset onboardingProgress 5
  preset seenFeatureAnnouncement.whisper 1
  preset hasTrackedWhisperAnnouncement 1
  mkdir -p "${VOICE%/*}" "${SETTINGS%/*}"
  # The app's own formatting, which jq would not produce.
  cat >"$VOICE" <<'EOF'
{
  "key" : "voice", "type" : "voice", "name" : "Voice to Text",
  "languageModelID" : "", "voiceModelID" : "large-v3-turbo",
  "language" : "auto", "prompt" : "", "diarize" : true
}
EOF
  cat >"$SETTINGS" <<'EOF'
{
  "favoriteModelIDs" : [ "large-v3-turbo" ],
  "modeKeys" : [ ],
  "replacements" : [
    { "id" : "62676365-2078-4C9C-B4D1-A233D3FFC536", "original" : "shimwa", "with" : "chezmoi" },
    { "id" : "62676365-2078-4C9C-B4D1-A233D3FFC537", "original" : "super whisper", "with" : "Superwhisper" }
  ],
  "vocabulary" : [ "Superwhisper", "Karabiner", "chezmoi" ]
}
EOF
}

says() { [[ "$output" == *"$1"* ]]; }
ran() { grep -qF "$1" "$LOG"; }
wrote() { grep -qxF "com.superduper.superwhisper $1" "$DEFAULTS_LOG"; }
wrote_nothing() { [ ! -s "$DEFAULTS_LOG" ]; }
json() { jq -c "$1" "$2"; }

# --- without the app -----------------------------------------------------------

@test "without superwhisper nothing is run, written or said" {
  superwhisper
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  wrote_nothing
  [ ! -s "$LOG" ]
  [ ! -e "$FILES" ]
}

# --- a fresh install -----------------------------------------------------------

@test "a fresh install is set up completely, then launched once" {
  installed
  superwhisper
  [ "$status" -eq 0 ]
  wrote "KeyboardShortcuts_toggleRecording -string $F19"
  wrote 'soundEffectTheme -string simple'
  wrote 'defaultPlaybackBehavior -string keepPlaying'
  wrote 'activeModeKey -string voice'
  wrote 'lastSelectedModeKey -string voice'
  wrote 'completedOnboarding -bool true'
  wrote 'hasLaunchedBefore -bool true'
  wrote 'onboardingProgress -int 5'
  wrote 'seenFeatureAnnouncement.whisper -bool true'
  wrote 'hasTrackedWhisperAnnouncement -bool true'
  [ "$(json '[.key, .type, .name, .languageModelID, .voiceModelID, .language, .prompt]' "$VOICE")" = '["voice","voice","Voice to Text","","large-v3-turbo","auto",""]' ]
  [ "$(json '.version' "$VOICE")" = 1 ]
  [ "$(json '.vocabulary' "$SETTINGS")" = '["chezmoi","Karabiner"]' ]
  [ "$(json '.replacements' "$SETTINGS")" = '[{"id":"00000000-1111-2222-3333-444444444444","original":"shimwa","with":"chezmoi"}]' ]
  [ "$(grep -c '^open ' "$LOG")" = 1 ]
  ! ran osascript
  says 'wrote its preferences, the voice mode, the word list'
  says 'superwhisper: launched'
}

@test "the settings are written before the first launch" {
  installed
  superwhisper
  [ "$status" -eq 0 ]
  # open is the last command, and the files were there when it ran.
  [ "$(tail -n 1 "$LOG")" = 'open -g -a superwhisper' ]
}

@test "push to talk, which onboarding sets to fn, is cleared" {
  installed
  settled
  preset KeyboardShortcuts_pushToTalk '{"carbonModifiers":0,"carbonKeyCode":63}'
  superwhisper
  [ "$status" -eq 0 ]
  grep -qxF 'delete com.superduper.superwhisper KeyboardShortcuts_pushToTalk' "$DEFAULTS_LOG"
  [ ! -e "$DEFAULTS_STORE/com.superduper.superwhisper.KeyboardShortcuts_pushToTalk" ]
}

@test "the files go to the folder the app was told to use" {
  installed
  preset appFolderDirectory "$BATS_TEST_TMPDIR/elsewhere"
  superwhisper
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/elsewhere/superwhisper/modes/voice.json" ]
  [ ! -e "$VOICE" ]
}

# --- a settled Mac -------------------------------------------------------------

@test "a settled, running superwhisper is left alone, quietly" {
  installed
  settled
  running
  cp "$SETTINGS" "$BATS_TEST_TMPDIR/settings.before"
  cp "$VOICE" "$BATS_TEST_TMPDIR/voice.before"
  superwhisper
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  wrote_nothing
  ! ran osascript
  ! ran open
  cmp "$SETTINGS" "$BATS_TEST_TMPDIR/settings.before"
  cmp "$VOICE" "$BATS_TEST_TMPDIR/voice.before"
}

@test "a settled superwhisper that was quit is opened, nothing else" {
  installed
  settled
  superwhisper
  [ "$status" -eq 0 ]
  wrote_nothing
  ran 'open -g -a superwhisper'
  [ "$output" = 'superwhisper: launched' ]
}

# --- a change ------------------------------------------------------------------

@test "a running superwhisper is quit before the write and opened after it" {
  installed
  settled
  running
  preset soundEffectTheme classic
  superwhisper
  [ "$status" -eq 0 ]
  wrote 'soundEffectTheme -string simple'
  # Only the key that differed.
  [ "$(wc -l <"$DEFAULTS_LOG" | tr -d ' ')" = 1 ]
  quit="$(grep -n osascript "$LOG" | cut -d : -f 1)"
  open="$(grep -n '^open ' "$LOG" | cut -d : -f 1)"
  [ "$quit" -lt "$open" ]
  says 'wrote its preferences'
  says 'superwhisper: restarted'
}

@test "a superwhisper that does not quit gets no write and no second copy" {
  installed
  settled
  running
  : >"$STUBBORN"
  preset activeModeKey default
  superwhisper
  [ "$status" -eq 0 ]
  wrote_nothing
  ! ran 'open'
  says 'did not quit'
}

@test "the voice mode gets its keys back and keeps the rest" {
  installed
  settled
  jq '.language = "en" | .voiceModelID = "s1-mini"' "$VOICE" >"$VOICE.new" && mv "$VOICE.new" "$VOICE"
  superwhisper
  [ "$status" -eq 0 ]
  [ "$(json '[.language, .voiceModelID, .diarize]' "$VOICE")" = '["auto","large-v3-turbo",true]' ]
  says 'the voice mode'
}

@test "the word list is a union: the Mac's entries stay, nothing is doubled" {
  installed
  settled
  cat >"$SETTINGS" <<'EOF'
{
  "favoriteModelIDs" : [ "large-v3-turbo", "s1-mini" ],
  "modeKeys" : [ ],
  "replacements" : [
    { "id" : "AAAAAAAA-0000-0000-0000-000000000000", "original" : "super whisper", "with" : "Superwhisper" },
    { "id" : "BBBBBBBB-0000-0000-0000-000000000000", "original" : "shimwa", "with" : "chez moi" }
  ],
  "vocabulary" : [ "Superwhisper", "chezmoi" ]
}
EOF
  superwhisper
  [ "$status" -eq 0 ]
  [ "$(json '.vocabulary' "$SETTINGS")" = '["Superwhisper","chezmoi","Karabiner"]' ]
  [ "$(json '.replacements' "$SETTINGS")" = '[{"id":"AAAAAAAA-0000-0000-0000-000000000000","original":"super whisper","with":"Superwhisper"},{"id":"BBBBBBBB-0000-0000-0000-000000000000","original":"shimwa","with":"chezmoi"}]' ]
  [ "$(json '.favoriteModelIDs' "$SETTINGS")" = '["large-v3-turbo","s1-mini"]' ]
  says 'the word list'

  # And the second run finds nothing to do.
  : >"$LOG"
  running
  superwhisper
  [ -z "$output" ]
  ! ran osascript
}

@test "a settings file jq cannot read is left alone" {
  installed
  settled
  printf 'not json' >"$SETTINGS"
  superwhisper
  [ "$status" -eq 0 ]
  [ "$(cat "$SETTINGS")" = 'not json' ]
  says 'left alone'
}

@test "without jq the files wait for the next apply and the app still starts" {
  installed
  export DOTFILES_JQ="$BATS_TEST_TMPDIR/no-jq"
  superwhisper
  [ "$status" -eq 0 ]
  [ ! -e "$VOICE" ]
  says 'no jq yet'
  ran 'open -g -a superwhisper'
}

# --- quarantine ----------------------------------------------------------------

@test "a flagged bundle that never ran is cleared before the launch" {
  installed
  echo com.apple.quarantine >"$ATTRS"
  superwhisper
  [ "$status" -eq 0 ]
  clear="$(grep -n 'xattr -dr com.apple.quarantine' "$LOG" | cut -d : -f 1)"
  open="$(grep -n '^open ' "$LOG" | cut -d : -f 1)"
  [ "$clear" -lt "$open" ]
  ! ran sudo
  says "clearing Gatekeeper's flag"
}

@test "an approved bundle keeps its flag and asks for nothing" {
  installed
  printf 'com.apple.quarantine\ncom.apple.provenance\n' >"$ATTRS"
  superwhisper
  [ "$status" -eq 0 ]
  ! ran 'xattr -dr'
  ! ran sudo
}

@test "a bundle that belongs to root is cleared through sudo" {
  installed
  echo com.apple.quarantine >"$ATTRS"
  chmod a-w "$DOTFILES_APPLICATIONS/superwhisper.app"
  superwhisper
  chmod u+w "$DOTFILES_APPLICATIONS/superwhisper.app"
  [ "$status" -eq 0 ]
  ran 'sudo '
  grep -q '^sudo .*xattr -dr com.apple.quarantine' "$LOG"
  says 'sudo password needed'
}

# --- the model -----------------------------------------------------------------

@test "a missing model is downloaded, announced, and checked into place" {
  installed
  rm "$MODEL"
  superwhisper
  [ "$status" -eq 0 ]
  says '1.6 GB'
  ran 'huggingface.co/ggerganov/whisper.cpp/resolve/'
  [ "$(cat "$MODEL")" = 'fake model' ]
  [ ! -e "$MODEL.part" ]
  says 'model downloaded'
}

@test "a present model is never downloaded again" {
  installed
  superwhisper
  [ "$status" -eq 0 ]
  ! ran curl
  [ "$(cat "$MODEL")" = 'model' ]
}

@test "a download that stopped keeps its part for the next apply" {
  installed
  rm "$MODEL"
  : >"$CURL_FAILS"
  superwhisper
  [ "$status" -eq 0 ]
  [ ! -e "$MODEL" ]
  [ -f "$MODEL.part" ]
  ran 'curl -fsSL --retry 3 -C -'
  says 'resumes it'
}

@test "a download that does not match its sha256 is thrown away" {
  installed
  rm "$MODEL"
  FAKE_MODEL='{"superwhisper":{"model":{"bytes":11,"sha256":"0000"}}}'
  superwhisper
  [ "$status" -eq 0 ]
  [ ! -e "$MODEL" ]
  [ ! -e "$MODEL.part" ]
  says 'does not match'
}

# --- the data ------------------------------------------------------------------

@test "the repo's model is the whisper.cpp file superwhisper downloads" {
  run render '{{ .superwhisper.model | toJson }}'
  [ "$output" = '{"bytes":1624555275,"file":"ggml-large-v3-turbo.bin","sha256":"1fc70f774d38eb169993ac391eea357ef47c88757ef72ee5943879b7e8e2bc69","url":"https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-large-v3-turbo.bin"}' ]
}

@test "a word with a quote in it survives the trip into the script" {
  installed
  FAKE_MODEL='{"superwhisper":{"vocabulary":["don'"'"'t"]}}'
  superwhisper
  [ "$status" -eq 0 ]
  [ "$(json '.vocabulary' "$SETTINGS")" = "[\"don't\"]" ]
}
