# dotfiles

My Macs, in one public repo, applied by [chezmoi](https://www.chezmoi.io).
One command turns a fresh Mac into my Mac; one command re-syncs a Mac that
already has it. The repo holds no secrets, so a new machine can clone it before
it has any credentials.

The checkout lives at `~/repos/caillou/dotfiles` on every machine. It was
called `caillou/mac-setup` until 2026-09-11; GitHub redirects the old URL.

## Set up a fresh Mac

```sh
sh -c "$(curl -fsLS get.chezmoi.io)" -- init --apply \
  --use-builtin-git=on \
  --purge-binary \
  --source ~/repos/caillou/dotfiles \
  caillou
```

That installs chezmoi, clones this repo, and applies it: Homebrew and packages,
fish, git and GitHub, asdf, the Claude Code CLI, Karabiner, superwhisper,
macOS defaults, the Dock, iTerm2, the display settings, the file types that open in VS Code,
and the checklist at the end.

The flags are not decoration:

- `--use-builtin-git=on` is required on a fresh Mac. `/usr/bin/git` is a
  Command Line Tools stub; chezmoi's automatic detection finds it and never
  falls back, and the stub opens the tools dialog and fails. The built-in git
  clones over HTTPS only, which is why this repo is public.
- `--purge-binary` deletes the curl-installed chezmoi once the apply is done.
  The Brewfile lists `chezmoi`, so Homebrew keeps it current from then on.
- `--source` fixes the checkout path. The config template records the path it
  was given, never a literal, so the same template works in CI.

### What it asks

Three questions, once per machine:

| prompt | default | effect |
|---|---|---|
| Managed by an employer | the answer of `profiles status -type enrollment` | no casks, no App Store apps |
| Install the personal package group | no | the personal formulae, casks and App Store apps |
| Install the embedded package group | no | platformio, open-ocd, dfu-util, gcc-arm-embedded |

The answers land in `~/.config/chezmoi/chezmoi.toml` under `[data]`. Edit them
there and the next apply uses the new values; `chezmoi init` never asks again.

Besides the prompts it needs your admin password, more than once. sudo's ticket
expires during `brew bundle` and `asdf install`, and the display step reads
preferences that belong to root on the first apply and after any change; a
settled Mac does not prompt for it. When Xcode is installed but has not
finished its first launch (after every Xcode update), the packages script runs
that launch, which asks for the password in a dialog. `gh` opens a browser window to
log in to GitHub, and macOS asks once for Automation consent when the wallpaper
is set through System Events. superwhisper asks for the Microphone and for
Accessibility on its first launch, at the end of the apply that installs it.
The quarantine flag is cleared before that launch, so Gatekeeper's
"downloaded from the internet" dialog does not appear.

The Safari settings (the Develop menu and the full URL in the address bar) need
one thing macOS never prompts for: Full Disk Access for the terminal running
the apply. Safari is sandboxed, and without it `defaults` writes to a file
Safari ignores while reporting success. The defaults script checks, skips the
Safari section with a message, and writes it on the next apply once the
terminal has been added under System Settings > Privacy & Security > Full Disk
Access. It quits Safari first, which restores its tabs on the next launch.

### How long

Two steps take almost all of the time and print almost nothing while they work:
the Homebrew installer, which downloads the Command Line Tools when they are
missing, and `brew bundle`. Budget the better part of an hour for the pair on a
fresh Mac, more when the cask list is long. Neither is hung. The superwhisper
script adds a third: the Whisper model is a 1.6 GB download, announced
before it starts, on the first apply only.

Everything is safe to re-run, so an interrupted bootstrap resumes with
`chezmoi apply`. Expect to run it twice anyway: Karabiner writes its config
file only on first launch, so the first apply skips the rules build and the
checklist tells you to launch the app. Launch it, then apply again.

## Re-sync a Mac

```sh
chezmoi update
```

That is `git pull` plus `chezmoi apply`. To look before it changes anything:

```sh
chezmoi diff
```

Alongside the file changes, `chezmoi diff` lists the scripts that would run and
prints their text. What it cannot show is their effect: chezmoi does not run
scripts in a dry run, so reading a script is as close as a preview gets.

Scripts 60, 61 and 62 (defaults, Dock, Downloads view) are change-triggered:
chezmoi re-runs them when their rendered content changes and skips them
otherwise. To force them without editing anything:

```sh
chezmoi state delete-bucket --bucket=entryState
chezmoi apply
```

The usual reason is an apply that ran before the tool it needed was there, for
example a Dock rebuild that skipped because dockutil had not been installed
yet. `entryState` is the bucket chezmoi keys `run_onchange_` scripts in;
`scriptState` is the one for the run-once Homebrew installer, so deleting it
instead re-runs the installer and none of the three.

A macOS upgrade is the other reason. The upgrade to 27 put Apple's default
wallpaper back and emptied the Desktop icon settings, and a change-triggered
script cannot know that: its text did not change, so it does not run. After a
major upgrade, delete the bucket and apply, then read the checklist.

`entryState` also holds what chezmoi last wrote to each file, the record behind
the "has changed since chezmoi last wrote it" prompt. Deleting the bucket
deletes that too, so the apply right after it rewrites a hand-edited file
without asking. Run `chezmoi diff` first and `chezmoi re-add` anything worth
keeping.

## Editing loop

Edit the real file in the home directory, the way you would without chezmoi.
Then:

```sh
chezmoi status                         # which targets drifted
chezmoi diff ~/.config/fish/config.fish
chezmoi re-add ~/.config/fish/config.fish
```

`chezmoi re-add` copies the file back into the repo. With no argument it
re-adds every modified plain file. It refuses templates, which is the point of
keeping almost nothing templated.

`chezmoi edit ~/.config/fish/config.fish` skips the round trip and opens the
source file directly; add `--apply` to write the result out at the same time.

Commit and push from the source directory:

```sh
chezmoi cd
git add -A && git commit && git push
exit
```

On the other Mac, `chezmoi update`. If both machines changed the same file,
chezmoi refuses to overwrite silently; `chezmoi merge ~/.config/fish/config.fish`
opens a three-way merge of the destination (the file in the home directory),
the target (the rendered source) and the source file itself.

## Two fish rules

**Settings go in a file, never in a universal variable.** Put them in
`~/.config/fish/config.fish`, or in a snippet under `~/.config/fish/conf.d/`,
which fish reads first. `set -U` writes to `~/.config/fish/fish_variables`,
which fish rewrites at will and this repo does not manage, so a universal
variable stays on the machine where you set it. `conf.d/00-settings.fish` is
where the ones worth keeping ended up.

**Themes are the exception, but not through `fish_config theme save`.** Fish's
own manual marks that subcommand "not recommended", and the reason is the rule
above: it writes the colours to universal variables, so they land in
`fish_variables` and stay on one machine. The theme this repo carries is
`conf.d/fish_frozen_theme.fish`, the `set --global fish_color_*` lines fish
wrote when it moved theme variables out of universal scope, and it is a managed
file like any other. So changing the theme is a normal edit: try one with
`fish_config theme choose <name>`, which lasts for the session and writes
nothing, then put the colours you keep into `conf.d/fish_frozen_theme.fish`,
`chezmoi re-add`, commit.

Plugins are declared in `~/.config/fish/fish_plugins`, one repo per line.
`jorgebucaran/fisher` is the fourth line on purpose: `fisher update` installs
exactly the list it is given, so leaving fisher out of its own list uninstalls
fisher. Script 20 installs fisher when it is missing and runs `fisher update`
whenever the file's hash changes.

## Which files are templates

A file is a template when it needs something only chezmoi knows: the source
directory path, a machine fact, or the hash of another file. That is chezmoi's
own config (`.chezmoi.toml.tmpl`), the Brewfile, the shared script preamble
(`.chezmoitemplates/facts.sh`) and everything in `.chezmoiscripts/`.

Everything that lands in the home directory is a plain file and uses `$HOME` or
`~`, never a template variable, so the two Macs with their different usernames
read the same bytes and `chezmoi re-add` round-trips every edit.

Templates are edited on the repo side and applied outwards. There is no way
back from the rendered copy.

## Adding a package

Formulae, taps, fonts and a few other casks live in
`.chezmoitemplates/Brewfile`, in a core block and two blocks guarded by the
`personal` and `embedded` flags. Fonts, Homerow, superwhisper, the Azure CLI
and the .NET SDK are casks but belong in the Brewfile because they install on
every Mac, a managed one included: no portal carries them. Maccy installs on
every Mac but a managed one, which has it from the App Store on the company's
licence, and alone gets the hand-install check described below.

Either order works:

```sh
brew install glow           # try it, then write it down
$EDITOR .chezmoitemplates/Brewfile
```

or add the line first and let `chezmoi apply` install it. The packages script
renders the Brewfile, appends the rows for this machine, and runs
`brew bundle` only when the result's hash changed or the last run failed.

A formula from a third-party tap needs the tap line written as
`tap "user/repo", trusted: true`. Since Homebrew 6 an untrusted tap is not
loaded at all, and a fresh Mac has never run `brew trust`, so the trust has
to travel with the Brewfile.

Casks and App Store apps are not in the Brewfile. They are rows in
`.chezmoidata/apps.yaml`, because two scripts read them:

```yaml
- { kind: cask, name: "obsidian", app: "Obsidian.app", group: core }
- { kind: mas, name: "409183694", app: "Keynote.app", group: core }
```

`kind` is cask or mas, `name` the cask name or the App Store id, `app` the
bundle in `/Applications` (empty when the package installs none, as with
ngrok), `group` one of core, personal, embedded. The packages script appends
the rows that belong on this machine, and only on an unmanaged Mac. A cask is
left out when its app is already in `/Applications` and Homebrew did not put it
there, so `brew bundle` never adopts or overwrites an app you installed by
hand. On a managed Mac the same table becomes the Self Service request list.

The generated Brewfile is at `~/.local/state/dotfiles/Brewfile`, not
`~/.Brewfile`. It is exactly what `brew bundle` ran with, appended casks
included, which makes it the file to check drift against:

```sh
brew bundle cleanup --file ~/.local/state/dotfiles/Brewfile
```

That lists what is installed but no longer in the list; `--force` actually
removes it. Nothing automates this, by design. Never edit that copy either, it
is rewritten on every apply.

node and python are not packages. They are pinned in `~/.tool-versions`, which
asdf reads as the global default. Change the version there, commit, apply; the
asdf script adds the plugin and installs the version but never runs `asdf set`,
which would fight the managed file.

.NET is a package, the cask `dotnet-sdk@10`, which runs Microsoft's own
installer. It asks for the admin password at the install and at every upgrade,
and both fail in an apply without a terminal. The cask brings `dotnet-sdk`
along, the newest .NET, which links `dotnet` into Homebrew's `bin`. Both SDKs
sit side by side under `/usr/local/share/dotnet`: the `global.json` of a repo
picks one, and without it the newest runs.

The formula `dotnet@10` is no substitute. Homebrew compiles it from source, and
its ASP.NET Core lacks public classes such as `IISServerOptions`, which
Homebrew calls
[an expected limitation](https://github.com/Homebrew/homebrew-core/issues/278754).
On a Mac that has the formula, remove it with `brew uninstall dotnet@10`.

## Adding a macOS setting

Find the key by diffing the whole defaults database around the change:

```sh
defaults read >/tmp/before
# flip the setting in System Settings
defaults read >/tmp/after
diff /tmp/before /tmp/after
```

[macos-defaults.com](https://macos-defaults.com) and the nix-darwin defaults
modules are the two catalogues still maintained in 2026. The mathiasbynens
script is a catalogue only; it has not been updated since 2020.

The setting goes in `.chezmoiscripts/run_onchange_after_60-defaults.sh.tmpl`,
in the section for its domain (keyboard, input sources, scrolling, trackpad,
screenshots, Finder, Safari, window manager, Dock, Control Center, wallpaper,
dictation and Spotlight shortcuts, Homerow, power). Write it with the
type macOS stored, which the diff shows you: `-bool`, `-int`, `-float`,
`-string`.

Order matters in that script. It quits System Settings first, because System
Settings holds its panes in memory and writes them back on quit, undoing
everything. Then the writes. Then `activateSettings -u`, the private tool that
makes keyboard, trackpad and pointer values take effect without logging out.
Then `killall Finder Dock SystemUIServer TextInputMenuAgent ControlCenter`,
the five processes that cache what was written. If your key belongs to some other process, kill it there too.

Nested values that `defaults write` cannot express go through
`defaults export`, an edit, and `defaults import` on that domain. The dictation
hotkey is the example: its parameter is larger than a signed 64-bit integer.
The same edit sets Spotlight's hotkey, so the symbolic hotkeys have one writer.
Never edit a plist file directly, cfprefsd's cache will clobber it.

Two things that look like defaults but are not. The Dock's contents come from
`.chezmoidata/dock.yaml`, one app path per line, rebuilt by script 61.
Downloads opening in list view sorted by Date Added is a `.DS_Store` record,
written by the Python module in `.downloads-view/`.

All three scripts are change-triggered, so editing the script or the data file
is what makes them run. See the re-sync section for forcing a run without an
edit.

## Karabiner

The rules are TypeScript, not JSON. `.karabiner/` holds a
[karabiner.ts](https://github.com/evan-liu/karabiner.ts) project: `src/index.ts`
with the rules, a `package.json` asking for karabiner.ts `^1.38.0`, and a
committed `package-lock.json` pinning it to exactly 1.38.0 so every machine
builds the same rules. The folder is dot-prefixed, so chezmoi ignores it
instead of writing it into the home directory.

`npm run build` runs the file, which writes the rules into the "Default
profile" of `~/.config/karabiner/karabiner.json` and leaves Karabiner's other
settings alone. That file is never committed: Karabiner rewrites it whenever it
feels like it, and it ignores a symlink in its place.

Script 50 runs on every apply and never fails it. It skips, with a message,
when Karabiner-Elements is not installed, when its config file does not exist
(Karabiner writes it on first launch), when `jq` is not there yet (Homebrew,
script 10) or when `npm` does not answer (the asdf node, script 40; the shim
alone is not enough). Whatever was missing, the next sync builds the rules.

The input to the build is `package.json`, the lockfile, `tsconfig.json` and
every file under `src/`. The script hashes them and says nothing when the hash
matches the one stored after the last successful build *and* the "Default
profile" in `karabiner.json` still holds rules. The second condition is what
catches a reinstall, a "restore to default" or a restored backup: Karabiner
recreates the file, the source has not changed, and the rules are rebuilt
anyway.

Before installing anything the script checks that the config file has a
profile named "Default profile", the one `src/index.ts` writes into;
karabiner.ts exits 1 without it, after a full `npm ci`. Without the profile it
prints the file's path and asks for the profile to be renamed or created in
Karabiner-Elements, and waits.

`npm ci` has its own hash, over `package.json` and the lockfile, stored in
`karabiner-deps.hash` once it succeeded. A rules file that does not build
costs an install once, not on every apply; the dependencies are installed
again when the package files change or `node_modules` is gone.

To iterate without applying:

```sh
cd ~/repos/caillou/dotfiles/.karabiner
npm run dev      # tsx watch src/index.ts, rebuilds on save
npm run update   # bump karabiner.ts deliberately, then commit the lockfile
```

Under `npm run dev` each save rebuilds and Karabiner picks the rules up itself,
so a change is live without an apply.

After a wake-from-sleep the daemons sometimes need a kick: the fish function
`karabinerRestart` does it.

What the rules do (Remote Desktop changes some of them, see below):

| keys | result |
|---|---|
| Caps Lock | tapped: Esc; held: ⌃ |
| ⇧ + Caps Lock | tapped: the real Caps Lock; held: ⇧⌃ |
| right ⌘ + i / j / k / l | ↑ / ← / ↓ / →, other modifiers pass through |
| right ⌘ + h | backspace |
| right ⌘ + u / o | previous / next tab |
| right ⌘ + V, right ⌥ + V | ⌃⌥V, Maccy's popup |
| ⌃ twice, ⌥ twice (either side), left ⌘ twice | F19, superwhisper's dictation |
| ⌘⇧Space | F20, Homerow's labels |
| Finder: ⌘↑ / ⌘↓, both ⌘ + i / k | top / bottom of the list; ⇧ extends the selection |

In Microsoft Remote Desktop and Jump Desktop, ⌘ and ⌃ swap places, so the
Windows shortcuts sit where the Mac ones are. The right ⌘ layer and Caps Lock
work as above but send Windows' keys (Ctrl+Tab for tabs). ⌘← / ⌘→ are Home /
End, ⌘↑ / ⌘↓ are Ctrl+Home / Ctrl+End, and Caps + a / e are Home / End. ⌘q
and ⌘⇧k stay with the client; their Windows versions are on Caps + q and
Caps + ⇧ + k. ⌃⌃ and left ⌘⌘ stay plain keys there, since the swap would
turn each into the other; ⌥⌥ still sends F19.

The Homerow rule is a workaround: ⌘⇧Space becomes F20, because Homerow 1.5.x only
reacts to every second press of a hotkey that contains Space
([homerow#212](https://github.com/nchudleigh/homerow/issues/212)). The
defaults script sets Homerow's shortcut to F20, a key its recorder cannot
record. It is a hack: drop both once
[homerow#212](https://github.com/nchudleigh/homerow/issues/212) and
[homerow#226](https://github.com/nchudleigh/homerow/issues/226) are closed
and the fixed release is installed, then record ⌘⇧Space in Homerow again.

A double ⌃, a double ⌥ (either side) and a double left ⌘ all send F19, a key
no keyboard has, and superwhisper listens on F19 (see `## superwhisper`).
Right ⌘ is left out because it is the layer key. Each key counts on its own,
and any key in between cancels the double tap, so typing ⌥-characters in a
row never triggers it. Apple's own ⌃⌃ dictation shortcut (symbolic hotkey
164) is switched off by the defaults script.

⌘Space opens Spotlight, macOS's own launcher. The defaults script turns on
symbolic hotkey 64 (Show Spotlight search) with ⌘Space, so a Mac where an
earlier launcher had switched it off gets it back; hotkey 65, Finder's search
window on ⌥⌘Space, is left as the Mac has it. Alfred held ⌘Space and the
clipboard history until 2026-12; Spotlight and Maccy replace it, and it is no
longer installed.

Which double tap gets used can be counted, on one Mac at a time. Each tap
appends a line, the date and `control`, `option` or `command`, to
`~/.local/state/dictation-taps/taps.log`, but only while that folder exists.
Nothing in this repo creates it. Start counting with
`mkdir -p ~/.local/state/dictation-taps`, stop with
`rm -r ~/.local/state/dictation-taps`, and read the tally with
`cut -d ' ' -f 2 ~/.local/state/dictation-taps/taps.log | sort | uniq -c`.

Homerow, Maccy and superwhisper start at login through launch agents chezmoi
writes to `~/Library/LaunchAgents/ch.caillou.homerow.plist`,
`ch.caillou.maccy.plist` and `ch.caillou.superwhisper.plist`, which run
`open -g -a` on the app. Each names its app's bundle identifier under
`AssociatedBundleIdentifiers`, so System Settings > General > Login Items
lists the agent under the app's name and icon instead of as "open". Each app's own "launch
at login" switch is a login item the app registers from inside, so nothing
outside the app can turn it on, and a fresh install would sit in
`/Applications` until someone double-clicks it. The script
`run_after_56-login-agents.sh.tmpl` loads each agent when its app is installed,
which launches the app right away, and reloads it after an edit to the agent
file; a loaded agent with an unchanged file is left alone, so an app you quit
stays quit until the next login. Loading an agent is often the app's first launch,
so the script clears Gatekeeper's quarantine flag on the bundle first, and
no "downloaded from the internet" dialog appears. Maccy, the clipboard manager, is a cask in
the Brewfile's core block on every Mac but a managed one, which has it from
the App Store on the company's licence; its settings and agent apply to that
copy too. A Mac may already have it from the App Store or a download: the
packages script drops the `cask "maccy"` line wherever `Maccy.app` exists without a
Caskroom entry, the rule the `apps.yaml` casks follow, so `brew bundle` never
adopts or overwrites that copy. `.chezmoiignore` skips Maccy's agent while
`/Applications/Maccy.app` is missing, and superwhisper's agent waits for its
bundle the same way, so each arrives with the apply after the one that
installs the app.

Karabiner turns right ⌘ + V and right ⌥ + V into ⌃⌥V, and `run_after_57-maccy.sh.tmpl` sets
Maccy's popup shortcut to ⌃⌥V. The same script writes the rest of the setup
made by hand on m5: paste on select (`pasteByDefault`), fuzzy search
(`searchMode`), 999 items of history (`historySize`), and text, RTF and HTML as
the only kinds of copy kept (`enabledPasteboardTypes`), so files and images
no longer land in the history. It runs on every apply rather than in the
defaults script, which re-runs only when its own text changes and would miss a
Maccy installed later. It writes only the values that differ, comparing the
list of types regardless of order, and then restarts a running Maccy once,
since Maccy reads its shortcut at launch. Maccy is
sandboxed: the writes reach its container only once Maccy has run, so on a
fresh install the script waits for the copy script 56
just launched, and otherwise leaves the settings to the next apply. When
macOS refuses a write into the container, the script says so in one line
and exits cleanly, and the next apply tries again.

Maccy's notifications are off: `run_after_58-notifications.sh.tmpl` clears
"Allow notifications" for every bundle id in its `SILENCED` list, for now
only Maccy. Since macOS 27 the switch lives in
`~/Library/Group Containers/group.com.apple.usernoted/Library/Preferences/group.com.apple.usernoted.plist`,
in the `apps` array, as bit 25 (33554432) of the app's `flags`; the old
`com.apple.ncprefs` domain is stale. The script exports that domain, clears
the bit with the system python, leaves every other bit and app alone,
imports it back and restarts cfprefsd, usernoted and NotificationCenter,
then reads it back and says so when macOS did not keep it. Before the
first write it keeps the domain as it was in
`~/.local/state/dotfiles/usernoted-before-notifications.plist`. An app has an
entry only once it has asked to notify, so a missing entry is one line and
the next apply tries again; it runs on every apply for that reason. A
settled Mac is neither written nor restarted, and a read macOS refuses (no
Full Disk Access) is one line and a clean exit.

## superwhisper

[superwhisper](https://superwhisper.com) does the dictation; Apple's
dictation is no longer set up. Apple's version started unreliably, stopped
halfway through a sentence, and misbehaved in web text fields. superwhisper
runs on its free tier with a local model, Whisper Large v3 Turbo, so no
audio leaves the Mac, and its "Voice to Text" mode has the language on
auto, so English, French and German need no switch. A double ⌃, ⌥ or left ⌘
sends F19 through Karabiner, and superwhisper toggles recording on F19.

The cask is in the Brewfile's core block. `run_after_54-superwhisper.sh.tmpl`
runs on every apply, and on a Mac where the app has never run it does
everything before the first launch:

- clears the quarantine flag, so Gatekeeper does not ask (the same rule as
  the quarantine paragraph under `## Managed Macs`, but on every Mac);
- downloads `ggml-large-v3-turbo.bin` (1.6 GB) from the pinned whisper.cpp
  commit on Hugging Face into `~/Library/Application Support/superwhisper/`,
  only when it is missing. It goes to a `.part` file that becomes the model
  only once size and sha256 match, and an interrupted download resumes on the
  next apply;
- writes the `com.superduper.superwhisper` defaults: F19 for recording, push
  to talk cleared (onboarding sets it to fn), the simple sound theme, keep
  playing media, the "voice" mode active, and onboarding and the one-off
  "Whisper models are now free" popup marked done;
- merges the "voice" mode's keys into `~/superwhisper/modes/voice.json`:
  local model, language auto, no language model, no prompt;
- merges the word list into `~/superwhisper/settings/settings.json`;
- opens the app when it is not running.

The two JSON files are the app's own and it rewrites them, so they are not
chezmoi targets, whose drift would stop every apply; jq merges the keys the
script owns into whatever is there. superwhisper keeps its settings in
memory and writes them back, so when something differs a running copy is
quit before the write and opened again after it. A settled Mac sees no
write, no restart and no prompt. The app's own "Launch on login" stays off;
the agent starts it.

To add vocabulary, edit `.chezmoidata/superwhisper.yaml`: a word under
`vocabulary` is spelled as written, and a `replacements` entry turns what
Whisper typed (`original`) into what should be typed (`with`). The merge is
a union: words and replacements added in the app on one Mac stay there, and
nothing is listed twice. A replacement matches on `original`, so changing
its `with` in the file changes it on every Mac. `chezmoi apply` restarts a
running superwhisper once to load the list.

A fresh install settles in two applies: the first installs, downloads and
launches; the login agent exists only once the app does, so it comes with the
second, which also merges the word list again after the app's self-update
rewrote it. Tried from scratch on the first Mac (app, data and preferences
removed): no Gatekeeper dialog, no setup window, the downloaded model used as
is. Microphone and Accessibility stay manual, see the checklist.

## Hammerspoon

`~/.hammerspoon` is three plain Lua files, applied like any other dotfile:
`init.lua`, `windows.lua` (the Ctrl+S window-layout modal) and
`status-message.lua`. No installer, no Lua toolchain, no tests. `init.lua`
watches the folder and reloads itself, so `chezmoi apply` is the whole edit
loop; Shift+Ctrl+backtick reloads by hand.

`~/.hammerspoon/Spoons` is never managed. Hammerspoon writes there at runtime.

`init.lua` installs the `hs` command line tool into `~/.local`. The installer
is two `ln -s` calls and creates no directories, so `dot_local/bin/.keep` and
`dot_local/share/man/man1/.keep` make chezmoi create `~/.local/bin` and
`~/.local/share/man/man1` on the first apply, before Hammerspoon ever loads.
A `.keep` file creates its folder and is never written itself.

A Hammerspoon from the portal runs translocated until its quarantine flag is
cleared, and its `hs` installer links into the throwaway copy, so the link
dies at the next restart. The quarantine script removes a link that dangles
or points into a translocated copy, and relaunches a translocated Hammerspoon
from `/Applications`, whose `init.lua` then writes a link that lasts.

Hammerspoon shows a dock icon and no menu bar icon. `init.lua` sets both
through `hs.dockIcon` and `hs.menuIcon`, which write the same preferences as
the two checkboxes in its settings window. Reload with Shift+Ctrl+backtick,
open the console by clicking the dock icon or with `hs -c "hs.openConsole()"`.

## iTerm2

iTerm2 loads its preferences from `.iterm2/` in this repo instead of
`~/Library/Preferences`. Script 63 sets four keys: `PrefsCustomFolder` and
`LoadPrefsFromCustomFolder` name the folder and switch to it, and the two
`NoSyncNeverRemindPrefsChangesLostForFile` keys turn "your changes will be
lost" into "save automatically". It skips when iTerm2 is not installed yet,
and it leaves the keys alone while iTerm2 is running: a running iTerm2 would
save the stock preferences it holds in memory over the repo plist on its next
quit. Quit iTerm2 and run `chezmoi apply` again.

The consequence is worth knowing: iTerm2 rewrites
`.iterm2/com.googlecode.iterm2.plist` when it quits, so changing a setting in
the UI shows up as repo drift. Quit iTerm2, `git status`, commit the plist like
any other edit. Those same four keys are excluded from what iTerm2
writes there, so no machine path or username reaches the committed file.

The same write-back loses an inbound change: run `chezmoi update` from inside
iTerm2 and the pulled plist survives only until iTerm2 quits, when it saves the
preferences it still holds in memory over the file. When the other Mac may have
changed iTerm2 settings, pull from another terminal, or quit iTerm2 first.

## Container runtime

[Colima](https://github.com/abiosoft/colima) runs the Docker engine in a Linux
VM, and `docker` is the command line client. Both are core formulae, and so is
`docker-buildx`, the client's plugin for `docker build`. Nothing starts the VM
at login; the tool that needs it does. By hand:

```sh
colima start --save-config=false
colima stop
```

The VM's settings are in `~/.colima/_templates/default.yaml`, here
`dot_colima/_templates/default.yaml`. "Template" is Colima's word; to chezmoi
it is a plain file. Colima reads it at a start when the VM has no
`~/.colima/default/colima.yaml`. chezmoi manages the template and not that
file, because Colima rewrites `colima.yaml` and deletes it with the VM, while
no start and no delete touches the template.

amd64 images need Rosetta: `softwareupdate --install-rosetta`. Without it
Colima prints a warning, starts anyway and emulates them with QEMU, which is
much slower.

- **Always start with `--save-config=false`.** A start without it saves
  `colima.yaml`, and from then on Colima ignores the template. To undo it, run
  `colima stop`, delete `~/.colima/default/colima.yaml` and start again.
- **Never run `colima restart`.** It skips the template: it stops the VM and
  then starts from `colima.yaml` alone, which does not exist here. Use
  `colima stop` and a start.

After an edit and an apply, a stop and a start bring new values for `cpu`,
`memory`, `rosetta` and `docker` to the VM. `disk` can only grow. `arch`,
`vmType` and `mountType` are fixed once the VM exists. To change one of those,
or to recover from a VM that is broken or was first started without the
template, delete it and start again:

```sh
colima delete
colima start --save-config=false
```

That keeps images and volumes; `colima delete --data` removes them too. A new
`runtime` needs `--data`, because the kept disk belongs to the old one and the
start stops with an error.

Without `docker-buildx`, `docker build` refuses options such as `--progress`.
docker looks for plugins in `~/.docker/cli-plugins`, so chezmoi writes a link to
the formula's binary there. The formula suggests a line in
`~/.docker/config.json` instead, but `docker login` rewrites that file. Docker
Desktop keeps a link of the same name. The first apply replaces it without a
question. When Docker Desktop has put its own back, the next apply stops at
"docker-buildx has changed since chezmoi last wrote it"; answer "overwrite", or
run `chezmoi apply --force ~/.docker/cli-plugins/docker-buildx`.

When a Colima upgrade adds keys to its
[default file](https://github.com/abiosoft/colima/blob/main/embedded/defaults/colima.yaml),
add them to the template and to the list in `tests/colima.bats`.

## Managed Macs

`managed` is answered once at init from `profiles status -type enrollment` and
stored in `~/.config/chezmoi/chezmoi.toml`. No script re-detects it, so
correcting a wrong guess means editing `managed = true` or `managed = false`
there and applying again.

On a managed Mac the apply installs formulae, fonts, Homerow, superwhisper, the
Azure CLI and the .NET SDK and nothing else. Casks and App Store apps are never
appended to the Brewfile, so Homebrew cannot fight the employer's software
distribution. Instead the report at the end lists the apps from
`.chezmoidata/apps.yaml`, in the groups this machine enabled, whose bundle is
missing from `/Applications` right now. That list is computed live, not
remembered from an earlier run. Rows that install no app bundle are left out,
because a portal of apps cannot hand you a binary like ngrok.

The Dock stays on screen on a managed Mac and hides itself on every other
one: script 60 writes `com.apple.dock autohide` from `is_managed`.

Apps that arrive later are picked up on the next apply. iTerm2, Karabiner and
Hammerspoon are each gated on being installed, so the sync neither fails nor
forgets them.

An app from the portal keeps the quarantine attribute its download got, and
nothing ever moves it in the Finder, so macOS runs it from a throwaway copy
under `/private/var/folders/.../AppTranslocation/` with a new path on every
launch. `run_after_55-quarantine.sh.tmpl` clears the flag on every app the
table names that carries it, through sudo when the bundle belongs to root.
An app that has been launched and approved by Gatekeeper is left alone: it
carries `com.apple.provenance`, runs from `/Applications` already, and SIP
refuses to strip its flag even for root. A Homebrew cask ends up in that
state too, since Cask writes a quarantine record of its own. A settled Mac
is not prompted. The script runs on a managed Mac only, where the portal is
an installer. superwhisper is the exception: it comes from Homebrew on every
Mac, and script 54 clears its flag before its first launch.

VS Code from the portal comes without the `code` command. The Homebrew cask
links it into `/opt/homebrew/bin`; a Self Service install links nothing. So
`dot_local/bin/symlink_code.tmpl` links `~/.local/bin/code` to the launcher
inside the app bundle. The template renders empty while the app is missing,
and chezmoi creates nothing from an empty symlink, so a Mac without VS Code
carries no dangling link and the apply after the app arrives adds it. lazygit's
managed config opens files in VS Code through that same `code` command, so it
works on both kinds of Mac once the launcher is there.

## File handlers

The code-related file types (Markdown, XML, CSV, JSON, YAML, the shells, the
web and systems languages, diffs) open in VS Code. The table is
`.chezmoidata/handlers.yaml`: one entry per app with its bundle id, its
bundle in `/Applications` and the extensions. Adding a type is one line
there.

`run_after_65-file-handlers.sh.tmpl` sets them through
[duti](https://github.com/moretension/duti), a core formula. Since macOS 26
that is not silent: macOS confirms every change with a Finder dialog, "Do you
want all documents with the extension .md to open with Code, or keep using
CotEditor?", one per file type, and duti does not wait for the answer. So the
script asks once per version of the table. It looks up the current handler of
every extension, sets the ones that differ, and stores the table's hash in
`~/.local/state/dotfiles/handlers.hash`; from then on the apply is silent and
an answer of "Keep", or a type reassigned by hand, stands until the table
changes. Answered "Keep" by mistake? Delete the hash and apply: only the
types that still point elsewhere are asked again.

The hash is stored only after a run that could do its work. An app that is not
installed yet is a retry on the next apply (on a managed Mac VS Code arrives
through Self Service), as is a type LaunchServices refused. An extension no
installed app declares is different: LaunchServices has no type for it, only a
`dyn.` identifier it makes up on the spot, and refuses to bind that. Such an
extension is skipped with a note, which is why the table lists no `fish` or
`jsonc`. To see what opens a type today:

```sh
duti -x md
```

## Manual checklist

Some of macOS cannot be set by a script. `run_after_90-report.sh.tmpl` runs
last on every apply and prints the items that apply to the machine in front of
you. The full list is here.

Every apply, while the app is installed:

- **Approve Karabiner-Elements** in System Settings: Privacy & Security >
  Input Monitoring for Karabiner-Core-Service and Accessibility for
  Karabiner-Elements; and under General > Login Items & Extensions the two
  background services, "Karabiner-Elements Privileged Daemons" and
  "Karabiner-Elements Non-Privileged Agents", plus the driver extension.
  Those are the names since Karabiner 15; older releases asked for
  `karabiner_grabber` and `karabiner_observer` instead. Whether an approval was
  already given lives in the TCC database, which no script may read, so this is
  printed as long as the app is there.
- **Approve Hammerspoon** in the same pane: Accessibility, plus Input
  Monitoring when a hotkey does not fire.
- **Approve Homerow** in the same pane: Accessibility. It asks on its first
  launch; the labels need the permission.
- **Approve superwhisper** in the same pane: Microphone and Accessibility. It
  asks on its first launch, which script 54 starts; Accessibility is what
  types the text into the app in front.
- **Approve Maccy** in the same pane: Accessibility. It asks the first time
  it pastes; pasting the picked entry into the app in front needs it.
- **Launch Karabiner-Elements once**, while
  `~/.config/karabiner/karabiner.json` does not exist. Karabiner creates the
  file and its Default profile on first launch; the next apply builds the rules
  into it.

Until the script that writes it records success in `~/.local/state/dotfiles/`:

- **Check the tracking speed** in System Settings > Trackpad and > Mouse. The
  defaults script writes it and reads it back through `hidutil`; the item
  disappears once the read-back agreed and left `pointer-speed-applied`.
- **Turn "Automatically adjust brightness" off** in System Settings > Displays,
  on every display. The display script does this through root's CoreBrightness
  preferences and reads it back (`auto-brightness-applied`).

Once, on a Mac that generated its own ssh key (`ssh-key-generated`):

- **Paste the public key into Azure DevOps**, under User settings > SSH public
  keys > New key. Azure DevOps has no API for keys, so this is the one upload
  that stays manual; GitHub gets the same key from `gh ssh-key add`. The report
  prints the key. Once it is pasted, stop the reminder with
  `rm ~/.local/state/dotfiles/ssh-key-generated`.

While `dotnet` is installed and its development certificate is not trusted:

- **Trust the .NET development certificate** with
  `dotnet dev-certs https --trust`, for https on localhost. It creates the
  certificate when there is none, and macOS asks for your password. The report
  looks with `--check`, so the item disappears once the certificate is trusted
  and comes back when it has expired.

On a Mac whose last package run failed (`packages-status`):

- **Finish the package install.** The report says what `brew bundle` exited
  with and names the entries still missing. Run `chezmoi apply` again in a
  terminal, where the .NET SDK's installer can ask for the admin password. On
  an unmanaged Mac a signed-out App Store is the usual cause when an App Store
  app is missing: sign in there first.

On a managed Mac:

- **Request the missing apps from the Self Service Portal.** The report lists
  them, as described above.

Every apply, while Homebrew is installed:

- **Upgrade the Homebrew packages** with `brew update && brew upgrade` when you
  want the latest versions. The packages script runs `brew bundle` only when
  the Brewfile changed or its last run failed, and `brew bundle` then upgrades
  every outdated entry along with installing the missing ones; on a settled
  Mac the apply upgrades nothing. `mas`, which installs the App Store entries,
  and the .NET SDK's installer need sudo, so those updates ask for the admin
  password and fail in an apply without a terminal.

The apply asks for your admin password more than once by design: the sudo
ticket expires during the long steps, and the display module reads preferences
that belong to root until `auto-brightness-applied` records that the flag is
off. After that it does not prompt.

## Layout

```
.chezmoi.toml.tmpl         prompts and machine facts, rendered to ~/.config/chezmoi/chezmoi.toml
.chezmoidata/apps.yaml     casks and App Store apps: kind, name, app, group
.chezmoidata/dock.yaml     the Dock allow-list, in order
.chezmoidata/handlers.yaml the default app per file type, see File handlers
.chezmoidata/superwhisper.yaml superwhisper's word list and its model, see superwhisper
.chezmoiremove             home-directory files a past commit wrote and later dropped
.chezmoitemplates/Brewfile formulae, taps, fonts and the casks that are not in apps.yaml
.chezmoitemplates/facts.sh shared script preamble: environment, predicates, markers
.chezmoiscripts/           everything the apply runs, see below
.downloads-view/           the Python module that writes the Downloads .DS_Store record
.iterm2/                   iTerm2's preferences folder, loaded and saved in place
.karabiner/                karabiner.ts source for the keyboard rules
dot_colima/                the settings of Colima's VM, see Container runtime
dot_config/private_fish/   fish; `private_` means mode 0700
dot_config/lazygit/        lazygit's config; its state and PR cache next to it are never managed
dot_hammerspoon/           init.lua, windows.lua, status-message.lua
dot_local/                 the `code` symlink and the folders the `hs` installer needs
private_dot_docker/        the link that gives docker its buildx plugin, see Container runtime
private_Library/           the launch agents that start Homerow, Maccy and superwhisper at login
dot_*                      the rest of the home directory, `dot_` standing in for the leading dot
docs/PRDs/                 the PRD and the research behind all of this
tests/                     bats suites, the Python unit tests, shellcheck and the secrets check
```

Scripts are numbered because chezmoi runs them in alphabetical order. The
two-digit prefix is the whole ordering rule, so `ls .chezmoiscripts` is the
current list and adding a script means adding one file with a free number:

| prefix | what runs there |
|---|---|
| `00` | the Homebrew installer, once, before any file is written |
| `10` | packages |
| `11` | the git pre-commit hook (lefthook) |
| `2x` | shells: fish plugins, the login shell |
| `3x` | GitHub and ssh |
| `4x` | developer tools: asdf, the Claude Code CLI |
| `5x` | keyboard, superwhisper, the quarantine flag on apps from the portal, the login agents, Maccy's settings, notifications turned off |
| `6x` | macOS settings: defaults, Dock, Downloads view, iTerm2, display, file handlers |
| `90` | the report, last |

Two rules behind the names. The Homebrew installer is the only `before`
script and the only one without the shared preamble, because chezmoi keys a
run-once script by its rendered content and an edit to the preamble would
re-run the installer. And only pure writers use `run_onchange_`: chezmoi
records a change-triggered script as done the moment it exits zero, so a script
that skipped because its tool was missing would never be retried. Every other
script runs on every apply and decides for itself, keeping its input hash and
its outcome in `~/.local/state/dotfiles/`.

That state directory is also where the generated Brewfile and the markers the
report reads live. Deleting a marker makes the report mention its item again.

## Tests

```sh
bats --jobs "$(sysctl -n hw.ncpu)" tests   # one bats file alone: bats tests/iterm2.bats
uv run --with ds_store python3 -m unittest discover -s tests
tests/shellcheck-scripts.sh
tests/secrets-check.sh
```

`--jobs` needs GNU `parallel`, which the Brewfile installs. Every test runs in
its own temporary tree, so the files run side by side without touching each
other.

Nothing there touches the machine it runs on: `HOME` and the XDG variables
point into a temporary tree, and brew, dockutil, asdf, fish, dotnet and Finder
are stubs. The same four run on every commit through lefthook, and CI runs them on
a macOS runner plus a dry-run apply. The pre-commit hook is not something a
clone carries: it lives in the checkout's `.git`, and chezmoi's built-in git
creates no hooks folder at all. Script 11 installs it on every apply where it
is missing, so a bootstrapped Mac commits through the hook from the first
sync on.

## History

The design, the alternatives that lost, and every captured value are in
[docs/PRDs/2026-09-10-chezmoi-mac-bootstrap/](docs/PRDs/2026-09-10-chezmoi-mac-bootstrap/):
[prd.md](docs/PRDs/2026-09-10-chezmoi-mac-bootstrap/prd.md) for the decisions,
[research-notes.md](docs/PRDs/2026-09-10-chezmoi-mac-bootstrap/research-notes.md)
for the sources and the readings they came from.

Two archived repos hold what did not move here:
[caillou/keyboard](https://github.com/caillou/keyboard) has the Hammerspoon
space-fn engine and its Lua test suite, and
[caillou/karabiner.ts](https://github.com/caillou/karabiner.ts) has the
original starter project the `.karabiner/` folder came from.
