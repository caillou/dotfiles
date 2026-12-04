# Dotfiles (chezmoi source)

`README.md` is the manual for this repo. Before proposing or making a change, read its section for that area (`## Layout` maps where everything lives; `## Karabiner`, `## Adding a package`, `## Adding a macOS setting`, `## Hammerspoon`, `## iTerm2` cover their areas). Much of the config is generated from source, such as the Karabiner rules from TypeScript in `.karabiner/`, so the file the app reads is often output. A change to behaviour updates that README section in the same commit.

A change lands on the machine through `chezmoi apply`, run right after the edit. Without a TTY the apply aborts at a target that changed outside chezmoi ("has changed since chezmoi last wrote it"). Show that drift with `chezmoi diff <target>` and let Pierre decide. Meanwhile, the build behind a script can run on its own (`npm run build` in `.karabiner`).
