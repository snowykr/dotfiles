# dotfiles

Personal shell, editor, terminal, and platform-aware macOS/Linux setup.

Two entrypoints have separate responsibilities:

- **`initialize.sh` configures the computer.** Run it on a new machine or to reapply installation changes.
- **`maintain.sh` keeps the installed checkout up to date.** It never runs initialization, installs packages, changes Git identity, applies macOS preferences, or invokes sudo. Its `local` subcommand only scaffolds the machine-local override files described below.

## Initialize

This repository is private. Install [Homebrew](https://brew.sh/) and run `brew install gh` on macOS, or run `sudo apt-get update && sudo apt-get install -y gh` on Ubuntu. Prepare the editor prerequisites listed below before running initialization.

```sh
gh auth login --hostname github.com --git-protocol https --web
gh auth setup-git
gh repo clone snowykr/dotfiles "$HOME/.dotfiles"
"$HOME/.dotfiles/initialize.sh" --dry-run
"$HOME/.dotfiles/initialize.sh"
```

Initialization detects the OS with `uname -s`, independently of the current login shell:

| Setting | macOS | Linux |
| --- | --- | --- |
| Shell configuration | `~/.zshrc` | `~/.bashrc` |
| Neovim configuration | Linked | Linked |
| Ghostty configuration | Linked | Unchanged |
| Appearance, clock, Dock, Finder | Applied | Skipped |
| System/display idle sleep | Disabled on all power sources | Unchanged |
| CLI installation | Homebrew | apt-get (Ubuntu/Debian) + official Starship installer |
| Tacit input method | Install/update latest via official installer | Skipped |
| Automatic maintenance (opt-in) | User LaunchAgent | systemd user service and timer |

The bundled editor configuration requires **Neovim 0.12 or newer**. On Linux, install a compatible [official Neovim build](https://github.com/neovim/neovim/releases) before initialization; distribution packages such as Ubuntu 24.04's Neovim 0.9.5 are too old. On macOS, missing Neovim is installed through Homebrew; upgrade an existing outdated installation first. Editor startup also checks this requirement before loading configuration modules or bootstrapping plugins: unsupported headless sessions exit with status 1, while attached UIs display the selected executable/version and remain open without loading this configuration.

Editor setup also requires Node.js **22.22.2 or newer** with npm (for the current TypeScript language server), Go, a working C compiler with C standard library development headers and a linker, and [tree-sitter-cli](https://github.com/tree-sitter/tree-sitter/releases) 0.26.1 or newer for automatic language-server/parser installation. Download/extraction tools `curl`, `tar`, `unzip`, and `gzip` must also be available. Install these development prerequisites before initialization (on macOS, Homebrew provides `node`, `go`, and `tree-sitter-cli`; Apple's Command Line Tools provide the C toolchain; on Ubuntu/Debian, `build-essential` includes the compiler and development headers). Tool preflight rejects missing or incompatible prerequisites instead of linking a known-broken editor setup. It compiles and links a small C probe with the first available `cc`, `gcc`, or `clang` in a private temporary directory, then removes it without executing the generated program. This probe also runs during `--dry-run`; custom compiler overrides and project-specific toolchains remain your responsibility. `--no-packages` skips tool installation/preflight and leaves these requirements to you.

For npm installations, the package is named `tree-sitter-cli` but the executable is `tree-sitter`. A global installation (`npm install -g tree-sitter-cli`) must expose the `bin` directory under `npm prefix -g` on your PATH; installing it only in a project's `node_modules` does not make it available to initialization. Tool preflight preserves your existing PATH order, reports the selected executable and rejected version, and retains execution errors instead of treating them as a missing installation. The old `tree-sitter/tree-sitter-cli` repository is deprecated because its source moved to [the main Tree-sitter repository](https://github.com/tree-sitter/tree-sitter/tree/master/crates/cli); the npm package itself is still maintained there.

Treesitter uses the rewritten `main` branch, not legacy release tags such as `v0.10.0`: those releases do not expose the `require("nvim-treesitter").install()` API used here. The plugin specification explicitly selects `main` and disables release-tag selection. Parser installation completion refreshes Neovim's runtime-directory cache so a newly created parser directory is discoverable on the first run. If an existing installation reports a missing install API, first verify `nvim --version` and upgrade the selected executable to 0.12 or newer. Preserve any local `config/nvim/lazy-lock.json` changes outside the checkout, then run `:Lazy update nvim-treesitter` and restart Neovim. Do not restore the entire lockfile blindly: it may contain intentional changes to other plugins. Updating dotfiles or plugin code alone does not upgrade Neovim or install the prerequisites above; ARM64 uses the same version/API requirements.

Neovim selects language servers using Mason's installability API, including platform-specific release asset targets. Unavailable packages are reported and excluded from installation and activation; for example, the current Mason clangd release has no Linux ARM64 asset. A server installation does not supply every project's toolchain: Rust projects also need a Rust toolchain supported by the installed rust-analyzer. Mason's automatic server installation runs in an attached editor UI, not a headless startup; an automated integration check must explicitly install servers or use a real UI. A failed lazy.nvim clone exits headless startup with status 1 without waiting for input; attached UIs retain the acknowledgement prompt. Treesitter detaches its own highlighter when a buffer changes to an unsupported filetype, without stopping another plugin's highlighter. The dashboard lists implemented actions only: recent files opens `Telescope oldfiles`, while `<leader>fh` remains help-tag search.

Missing remaining CLI tools are installed: ripgrep, fd, Starship, eza, gh, and lsof. Homebrew CLI and optional `--homebrew` bundle installations use `HOMEBREW_NO_ASK=1` to skip confirmation questions; apt already uses `-y`, and the Starship installer uses `--yes`. This does not bypass administrator authentication or OS security permissions. Package names are mapped to executables (`ripgrep` → `rg`); Linux uses `fd-find` → `fdfind`. Linux package availability is checked before the install batch; releases without a required package (for example, Ubuntu 22.04 without eza) require manually installing it or using a newer release. After installation, required executables must actually be available on the selected PATH (including Linux's `fd`/`fdfind` alternative); a successful package-manager exit alone is not sufficient. Missing commands cause a visible failure with PATH/link repair guidance rather than forced linking. macOS zsh settings resolve the Homebrew prefix for Apple Silicon and Intel Macs while preserving the caller's existing prefix order. Absolute and relative rc symlinks resolve shared shell configuration independently of the launch directory. Ghostty working-directory reports percent-encode unsafe URI bytes, including terminal controls, and escape tmux passthrough correctly.

On macOS, every explicit initialization installs or updates [Tacit](https://github.com/iamallyouneed/Tacit), even when it is already installed. The helper downloads the [official latest-release installer](https://github.com/iamallyouneed/tacit/releases/latest/download/install.sh) completely into a private temporary directory, then runs it with `/bin/sh` and the arguments `--edition enkoja --languages ja,en,ko`, and cleans up. This selects the Japanese-capable `tacit-macos-ja.zip` and installs/enables Japanese → English → Korean in that Esc-cycle order without confirmation or language-selection prompts. The installer runs with closed stdin; failed downloads or setup commands still fail initialization. “Latest” is resolved at invocation, not pinned by this checkout. `--dry-run` neither downloads nor executes it; `--no-packages` opts out. `--no-macos` skips preferences only and **does not skip Tacit**. Maintenance never installs or updates Tacit.

This executes trusted upstream code: the installer chooses the platform package and checks its SHA-256; that checksum checks corruption, not independent authenticity. The upstream installer installs the unsigned app at `~/Library/Input Methods/tacit.app` and commands at `~/.local/bin/tacit` and `~/.local/bin/tacit-config`, and removes quarantine attributes. Explicit language selection skips the first-run welcome browser. Each initialization reapplies the Japanese-capable edition and `ja,en,ko` language order, while retaining unrelated settings and learned data. **Log out and back in, then manually add Tacit as an input source in System Settings → Keyboard → Text Input → Edit.**

Git identity is set to `snowykr` / `jun.koo@snowy.kr`. Application configuration is linked under `${XDG_CONFIG_HOME:-$HOME/.config}`; a custom configuration root must be absolute. Before any setup side effects, initialization resolves destination parents and refuses paths inside the checkout, including ancestor symlinks into it. It also refuses real destination directories that contain the checkout, since backing up such a directory would move the source itself; backing up a final symlink does not move its referent. Destination paths must not contain `..` components, newlines or carriage returns; dangling or non-directory ancestors are also refused. Existing correct final symlinks remain supported. Backup storage is subject to the same checkout-overlap protection. Existing configuration is backed up under `~/.dotfiles-backups/` before linking. Repeated initialization leaves matching links and preferences unchanged. It does not change the login shell with `chsh`.

Automatic maintenance is **off by default on a fresh setup**. To opt in during initialization, run `./initialize.sh --auto-update`; after successful setup it registers maintenance for a `main` checkout with an `origin` remote. Registration is skipped on development branches. Plain initialization and its dry-run never change scheduler registration, including on repeat runs. To stop an already-enabled schedule, explicitly run `./maintain.sh disable`. Private-repository credentials must work without a terminal prompt; authentication is not performed by a scheduled job.

Options:

- `--dry-run`: preview without changing installed configuration, preferences, Git configuration or scheduler registration. Editor preflight still compiles/links and cleans up its private temporary C probe.
- `--auto-update`: opt in to automatic maintenance after successful setup. Omit it to leave existing scheduler state untouched.
- `--no-packages`: skip tool installation/preflight, including Tacit on macOS. On distributions without apt-get, install the listed tools manually and use this option.
- `--no-macos`: leave macOS appearance, clock, Dock, Finder and power settings unchanged; package installation, including Tacit, still runs.
- `--shell zsh|bash`: override the OS-selected shell configuration.
- `--homebrew`: additionally install macOS apps and fonts from `Brewfile`.
- `--gjcdev`: also prepare the development CLI below. Cannot be combined with `--no-packages`.

macOS preferences include Dark appearance, a digital 24-hour clock with seconds and no AM/PM label, an auto-hiding Dock, and Finder path/file-extension display. Clock date/day options are preserved. Clock changes restart ControlCenter when it is running for the current user. Absent Dock/Finder/ControlCenter processes are not errors during headless setup; process-query and signalling failures still fail visibly.

Power setup uses `sudo pmset -a sleep 0 displaysleep 0` only when a power profile differs. This disables idle timers, **not** loginwindow's explicit display-off requests when locking. A dark screen does not prove that the system is asleep. Closing the lid, choosing Sleep or exhausting the battery can still suspend the Mac. Keeping the screen on increases battery use; connect power for long-running work. `caffeinate -di` can hold temporary display/system idle-sleep assertions when needed; initialization does not install an always-running caffeinate process.

To review or apply macOS preferences separately:

```sh
"$HOME/.dotfiles/scripts/macos-defaults.sh" --dry-run
"$HOME/.dotfiles/scripts/macos-defaults.sh"
```

## Windows PowerShell

Use Windows PowerShell 5.1 or PowerShell 7. Install [Microsoft App Installer](https://learn.microsoft.com/windows/package-manager/winget/) for WinGet and bootstrap Git (`winget install --exact --id Git.Git --source winget`) before cloning. Authenticate to the private repository with Git Credential Manager or `gh auth login` and `gh auth setup-git` before cloning over HTTPS.

```powershell
git clone https://github.com/snowykr/dotfiles.git "$HOME\.dotfiles"
Set-Location "$HOME\.dotfiles"
.\install-windows.ps1 -WhatIf
.\install-windows.ps1
```

The installer adds a managed block to the current PowerShell edition's user-wide profile, preserving unrelated content and backing up an existing profile beside it. Run it separately from each edition you use. It installs missing Git, GitHub CLI, uv, Go, Starship, eza, Bun, Rustup (stable, minimal), pyenv-win and NVM for Windows. Existing global Git identity values are kept, except the previous dotfiles email is updated to `jun.koo@snowy.kr`. `-NoTools`, `-NoGitConfig` and `-NoProfile` skip the corresponding steps. `-WhatIf` previews writes and installs without making them. Package installers may require elevation; reopen PowerShell after setup to pick up new PATH entries. Sign in to `gh` separately if needed.

Use `pyenv install <version>` and `pyenv global <version>` to select Python. Use `nvm install <version>` and `nvm use <version>` to select Node; NVM installation is skipped when standalone Node is found. Migrate standalone Node deliberately rather than having setup uninstall it. Rust's default MSVC target also needs Visual Studio Build Tools with the C++ workload and Windows SDK to link native binaries.

The PowerShell profile includes the shared Git, npm and shell shortcuts. `h` goes home (spell out `Get-History`), and `hr` runs Herdr when installed. Windows uses `gcm` for `gc` (Git commit; spell out `Get-Command`), `gundo` for `gu` and `npi` for `ni`. Starship initializes in an interactive console when installed and PSReadLine supports `InViCommandMode`; older sessions keep the default prompt until PSReadLine is updated. `l` uses eza when available. `gbb` uses `git switch` when `git-switchbranch` is unavailable. Use `-GjcDev` to prepare `gjcdev` and enable it in CMD (incompatible with `-NoTools`). `rc` opens the user-wide PowerShell profile in a terminal editor.

When Windows OpenSSH still defaults to `cmd.exe`, start a PowerShell terminal with `ssh -t user@host powershell.exe -NoLogo`. The PTY also lets `c` clear the screen. Use `s` to refresh the current session's PATH from Windows and reapply the profile environment over SSH. This includes executables installed in `~\.local\bin` (such as Claude Code), `$env:BUN_INSTALL\bin` and `~\.opencode\bin`. To load new shortcut definitions in an already open shell, run `. $PROFILE.CurrentUserAllHosts` in that shell. Keep machine-specific settings outside Git in `%LOCALAPPDATA%\dotfiles\local\profile.ps1`.

From the installed checkout on `main`, run `./maintain-windows.ps1 -Action update` to check for updates now. Opt in to a 15-minute background check with `./maintain-windows.ps1 -Action enable`. The task runs under your signed-in user account without opening a terminal. Git must be able to reach the private `origin` without prompting. Updates only fast-forward a clean `main` from `origin/main` and leave package installation and setup to the installer.

Run `./maintain-windows.ps1 -Action enable` once after pulling this change to switch an existing console-based task to the background launcher and keep its schedule. Use an elevated PowerShell session under the same account if the task was registered as administrator. `-Action status` shows the launcher and recent results, and `-Action disable` removes the task.

## GJC development CLI

`gjcdev` runs the TypeScript CLI from a separate [GJC](https://github.com/Yeachan-Heo/gajae-code) `dev` checkout. It does not replace `gjc`. Shell startup and ordinary launches never bootstrap or update the checkout. WSL and native Windows use separate installations. In Zsh with the native Bun executable on PATH (not a shell wrapper), fresh and resumed CLI launches use `gjc` as `argv[0]` so Ovis can match the foreground process to the GJC extension's transcript. This does not rename `gjcdev update`, unrelated Bun commands or Bash launches.

- During setup, use `./initialize.sh --gjcdev` (macOS/Linux/WSL) or `.\install-windows.ps1 -GjcDev` (Windows). The Unix option uses npm to install missing Bun; Windows uses WinGet. Previews do not clone or build. Reload your shell after setup. On Windows, sign out and back in to pick up the CMD launcher on the user PATH. CMD calls Windows PowerShell 5.1, so its effective execution policy must allow local scripts in a **new** process (`powershell.exe -NoProfile -Command Get-ExecutionPolicy`). A process-only policy used for setup does not persist; consult your administrator if scripts are restricted.
- In an already configured Bash, Zsh or PowerShell session with Git and Bun available, run `gjcdev update` for **both first install and updates**, then `gjcdev --version`. Use a working Rustup and native C/C++ toolchain (MSVC and Windows SDK on Windows). Allow space and time for a Rust toolchain download and native compilation.
- The default is `gjc-upstream-dev` in your home directory. To reuse an existing Mac checkout, put `export GJCDEV_REPO="$HOME/Documents/coding/gajae-code-upstream"` in `~/.config/dotfiles/local/shell.sh` before reloading Zsh. On Windows set `$env:GJCDEV_REPO` in `%LOCALAPPDATA%\dotfiles\local\profile.ps1`. Use an absolute path without `..` components outside the linked configuration directories. Export the override in the installer process as well when running setup. No directories are moved. When switching from the old Mac default, open a new shell: sourcing `.zshrc` alone leaves the old `GJCDEV_REPO` variable in memory. To adopt the new default in an existing shell without an intentional override, run `unset GJCDEV_REPO; source ~/.zshrc`.

`update` clones a missing checkout or fast-forwards a clean `dev` branch from the official `origin`. It refuses other branches, local changes (including untracked files), unrelated directories and local-only commits. Resolve them manually; do not reset your work. Each successful sync runs `bun install --frozen-lockfile` and `bun run build:native` from that checkout, executing upstream code. A failed build does not roll back the sync: fix the cause and rerun `gjcdev update`. Do not edit or switch branches during an update. After an interruption, check for a running update before removing a stale empty `<checkout>.gjcdev-lock` directory.

## Maintain

```sh
"$HOME/.dotfiles/maintain.sh" update           # Update now
"$HOME/.dotfiles/maintain.sh" update --dry-run # Inspect eligibility without fetching
"$HOME/.dotfiles/maintain.sh" status           # Checkout, scheduling and recent results
"$HOME/.dotfiles/maintain.sh" enable           # Enable or refresh automatic maintenance
"$HOME/.dotfiles/maintain.sh" disable          # Disable automatic maintenance
```

`enable` and `disable` also accept `--dry-run`. `status` is read-only and uses the cached `origin/main`; it does not contact the remote. A dry-run update does not fetch or modify refs, logs or locks.

### Update safety

Updates operate on the actual installed repository path, not a hardcoded `~/.dotfiles` path. GitHub `origin/main` is the source of configuration; fast-forward eligibility requires a clean `main` checkout targeting it. Keep the installed checkout on `main` and do not switch branches while maintenance is running. Use a separate clone for development.

- Modified, staged or untracked files: skip without changing local work.
- Development branch, detached HEAD or an in-progress Git operation: skip.
- Local commits ahead of or diverged from upstream, including upstream rewrites: skip.
- Network/authentication failure: record an error and retry at the next scheduled run.
- Concurrent updates: only one obtains the update lock.
- Fetches are bounded by a 90-second watchdog. Branch, cleanliness and HEAD are checked again after fetching, but these checks do not atomically protect the checkout during the fast-forward.

**Supported concurrency contract:** the installed checkout must not be switched or edited by another process during maintenance. Guards detect some violations of that contract; they do not make concurrent interactive Git operations safe or guarantee zero staged residue.

The update lock serializes maintenance runs, **not interactive Git commands**. A reference-transaction guard checks the expected refs and that HEAD still names `main` when each transaction is prepared; this is not atomic checkout protection. Observed switches cause a skip or failure, not an automatic branch change. In the tested mid-merge independent-switch case, the switch succeeds and the guard rejects the final reference transaction, leaving both branch tips unchanged but downloaded changes staged in the index and present in the working tree. This residual state is an accepted failure outcome, not a clean-checkout guarantee: maintenance warns you to inspect the checkout manually and does not roll it back. Other interleavings can escape the checks, and there is no universal guarantee that refs or files remain unchanged. Disable scheduling and confirm no update is running before switching branches in the installed checkout.

Every update also re-verifies that the checkout is still `main` after a successful fast-forward. Below Git 2.28 the guard is unavailable, so maintenance skips the update in both real and preview runs instead of merging unguarded; upgrade Git, or fast-forward manually with `git -C <repo> pull --ff-only`. Interactive Git use in an installed checkout is still discouraged: use a separate clone for development and confirm no update is running before changing branches there.

There is no automatic stash, reset, rollback, rebase or branch switch. User Git hooks are disabled for maintenance operations; the fast-forward uses only the generated reference-transaction guard. This is not a sandbox. Use only a trusted `origin`: fetched shell and app configuration will be used when those programs next load it, and the fetched `maintain.sh` will execute unattended on the next scheduled run.

Logs and the update lock live outside the repository at `${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles`. External symlinked state storage is supported: containment checks use its physical location, while scheduler registration retains the logical `XDG_STATE_HOME` and `dotfiles` path. Update and macOS scheduler logs rotate at 64 KiB, keeping one previous file. If an updater is force-killed or the machine loses power, `status` can report a stale lock. Confirm no update is running before removing the reported `update.lock` directory; maintenance does not steal a lock from another process.

Keep machine-specific shell changes in `~/.config/dotfiles/local/shell.sh` rather than editing the tracked files; run `maintain.sh local` to create it (see Per-machine overrides).

The Neovim plugin lockfile is deliberately tracked source. `:Lazy update` (and install/clean operations that rewrite the lockfile) can modify it through the configuration symlink, so maintenance then pauses just as it does for any other local source change. Review and commit the intended lockfile changes through the repository workflow, or deliberately discard only those changes after review, before automatic checkout updates can resume. Unattended maintenance never discards plugin-lock changes; explicit `recover --discard-changes` discards them along with all other tracked edits.

### Explicit manual recovery

Unattended `update` never invokes recovery. When it stops, diagnostics list checkout changes and print a shell-quoted recovery command for the actual installed path and state directory. Review/back up those changes first, including any staged residue from a rejected mid-update race.

#### 1. Select the installed checkout and inspect it

Use the exact repository path printed by the update diagnostic, not a development clone. For installations in `~/.dotfiles-main`:

```sh
DOTFILES_REPO="$HOME/.dotfiles-main"
/bin/sh "$DOTFILES_REPO/maintain.sh" status
/bin/sh "$DOTFILES_REPO/maintain.sh" recover
```

For an installation in `~/.dotfiles`, change `DOTFILES_REPO` accordingly. If the diagnostic includes `XDG_STATE_HOME=...`, retain that same value for every command below so they share the scheduler's lock and logs. Plain `recover` only previews: it does **not** repair anything or fetch new history.

#### 2. Pause scheduling and back up work

Stop editors and interactive Git operations in this checkout. Inspect `status` and wait for any active maintenance to finish **before** disabling scheduling, especially on macOS: unloading the LaunchAgent can interrupt its running updater. If automatic maintenance is enabled, pause it once the active run has finished:

```sh
/bin/sh "$DOTFILES_REPO/maintain.sh" disable
/bin/sh "$DOTFILES_REPO/maintain.sh" status
```

On Linux, disabling the timer leaves an already-running update service running. On macOS, `launchctl bootout` unloads the job and may interrupt it. Disabling alone is **not proof that maintenance has finished**: recheck status, process/lock ownership, and checkout state before proceeding. If an update started between your checks, wait for it or inspect an interrupted run; do not remove an active lock to force recovery. Copy any work you need to keep **outside this checkout**, including staged edits, Neovim's tracked `lazy-lock.json`, and local commits. A full checkout backup including `.git` preserves more than a plain `git diff`, which does not include every kind of local work. Recovery makes no automatic backup.

#### 3. Preview, then explicitly discard

```sh
/bin/sh "$DOTFILES_REPO/maintain.sh" recover --discard-changes --dry-run
```

Read the affected paths, configured `origin`, and local-main commit list. The preview uses cached remote history; actual recovery fetches again and prints the updated commit-loss list before discarding. **The command below is destructive and does not ask for another interactive confirmation:**

```sh
/bin/sh "$DOTFILES_REPO/maintain.sh" recover --discard-changes
```

The `--discard-changes` flag is your acknowledgement. Never add this command to the automatic scheduler.

#### 4. Verify and resume

Successful recovery prints `Recovered: main -> <commit>`. Check the result:

```sh
git -C "$DOTFILES_REPO" branch --show-current  # main
git -C "$DOTFILES_REPO" status --short         # empty
/bin/sh "$DOTFILES_REPO/maintain.sh" status
```

If scheduling was enabled before you paused it, restore it only after verifying recovery:

```sh
/bin/sh "$DOTFILES_REPO/maintain.sh" enable
```

Open a new shell or reload/restart affected applications to use the recovered configuration.

#### Refusals and partial failures

| Message or condition | What to do |
| --- | --- |
| Untracked/ignored paths | Move the listed paths outside the checkout; even noncolliding files cause refusal. Do not delete them blindly. |
| Update lock exists | Wait for the running operation. For a stale lock, follow the ownership checks in **Update safety**; do not bypass an active lock. |
| Git operation in progress | Finish or deliberately abort that operation yourself after reviewing its changes. |
| Missing `main`, sparse checkout, or submodules | This recovery command does not support that checkout; inspect it manually. |
| Fetch/authentication/network failure | Fix connectivity or credentials; fetch failure occurs before tracked edits are discarded. |
| Failure after switching/reset starts | Some changes may already have been discarded and the branch may be `main`. Inspect status and your backup before retrying; there is no automatic rollback. |

#### Destructive scope and limits

**Recovery discards all tracked staged/working-tree edits and local `main` commits absent from freshly fetched `origin/main`.** It warns before mutation, fetches with the update watchdog, switches explicitly to the existing `main`, then resets only `main` to the verified fetched commit. It does not create/delete branches or reset a starting non-`main` branch tip; `main` is reset even when you started on `main`. Uncommitted tracked edits are discarded regardless of the starting branch. Fetch failure leaves your checkout work intact. Trust the configured `origin` before acknowledging: its configuration and scripts will replace yours.

Recovery shares the update lock and cleanup, disables user hooks, and guards reset reference transactions. It refuses in-progress Git operations, missing `main`, sparse checkouts, submodules, and **any untracked or ignored paths**, even noncolliding ones. Move those paths outside the checkout yourself first; recovery never runs `git clean`. Preview neither fetches nor writes refs, index, state, logs or locks; its commit list uses cached upstream history.

Stop editors and interactive Git operations before recovery. The maintenance lock does not exclude those processes; preflight checks and reference guards are not atomic worktree protection. Concurrent external writes/switches can still cause a partial failure, so do not race recovery. A refusal after switching may leave you on `main`; inspect rather than retrying blindly.

### Scheduling

- **macOS:** `com.snowykr.dotfiles.update` user LaunchAgent, every hour at minutes 00, 15, 30 and 45. Missed calendar events are coalesced after waking. No KeepAlive process or wake schedule is installed.
- **Linux:** `dotfiles-update.service` and `.timer` in the systemd user manager, every 15 minutes with `Persistent=true`. Missed calendar runs are caught up when the timer is activated. A reachable systemd user manager, `systemctl`, and `busctl` are required; unsupported systems fail explicitly rather than silently installing a different scheduler. User-manager lifetime determines whether it runs while logged out.

Linux keeps owned unit source files under the maintenance state directory's `systemd/` subdirectory. Registration uses the running manager's D-Bus unit-file methods to create persistent links in **that manager's** configuration directory, not the invoking shell's unit search path. A one-off caller `XDG_CONFIG_HOME` is preserved in the scheduled service environment without needing to match the manager's startup environment. Disable removes the timer registration and both manager links, without stopping an already-running update service. Disable the existing registration using its original state directory before changing `XDG_STATE_HOME`; conflicting unit names or foreign manager definitions are never overwritten.

On macOS, enabling or previewing enable refuses an already-loaded label without a preexisting owned definition; it never claims an unknown job merely by creating a matching plist.

Both schedule `/bin/sh <installed-repo>/maintain.sh update`, without sudo. Absolute paths and an explicit PATH are registered because schedulers do not load `.zshrc` or `.bashrc`. `maintain.sh enable` refreshes definitions after scheduler-related changes.

### Receiving changes versus applying installation changes

| Remote change | Action |
| --- | --- |
| Existing aliases or shell configuration | Download with `maintain.sh update`, or automatically when enabled; open a new shell or source its config |
| Existing Neovim/Ghostty configuration | Download with `maintain.sh update`, or automatically when enabled; reload/restart the app as needed |
| New configuration links | Run `initialize.sh` again |
| New packages or apps | Run `initialize.sh` again |
| macOS system preferences | Run `initialize.sh` again |
| Scheduler definitions | Run `maintain.sh enable` again |

The maintenance command never calls initialization after updating. Updating linked files does not forcibly reload running shells or applications.

Ghostty uses JetBrainsMono Nerd Font Mono for its main font and [Pretendard](https://github.com/orioncactus/pretendard) for Hangul. The macOS `--homebrew` bundle installs both. On an existing Mac without Pretendard, run `brew install --cask font-pretendard` after updating, then restart Ghostty; maintenance does not install the font.

## Per-machine overrides

Machine-specific settings live outside the checkout, so updates never overwrite them and never have to be blocked to keep them:

```sh
"$HOME/.dotfiles/maintain.sh" local
"$HOME/.dotfiles/maintain.sh" local --dry-run
```

`local` creates `~/.config/dotfiles/local/` and fills in only the missing files; existing content is never rewritten, and `--dry-run` reports what it would create without writing. It never touches the checkout, never reads maintenance state, and never discards changes, so it also works on a dirty or out-of-date installation. The path is always `~/.config/dotfiles/local`, independent of `XDG_CONFIG_HOME`, because the Ghostty include cannot expand environment variables. A `~/.config/dotfiles/local` that is a symlink or a non-directory is refused rather than followed. Both real and preview runs resolve existing ancestor symlinks before checking the destination: a path equal to or inside this checkout is refused before any directories or files are created. Ancestor symlinks to locations outside the checkout are supported. `HOME` must be absolute and must not contain `..` components. Repository, maintenance-state and local-override paths containing newlines or carriage returns, including resolved ancestor targets, are rejected rather than rewritten. Do not move or relink these directories while the command runs; path validation is not filesystem locking.

| File | Loaded by | Effect |
| --- | --- | --- |
| `shell.sh` | `shell/zshrc`, `shell/bashrc` | sourced last, after every dotfiles shell setting; both shells source it, so keep it POSIX `sh` |
| `nvim.lua` | `config/nvim/init.lua` via `config/local.lua` | run last in `init.lua`, after options, keymaps and the lazy.nvim plugin manager |
| `ghostty.conf` | `config/ghostty/config` (`config-file = ?~/.config/dotfiles/local/ghostty.conf`) | included after the directives above it |

Each hook is a file test, so a missing file is not an error and unused templates can be deleted. Because each runs last, later settings win: shell options, variables and aliases; Neovim `vim.opt`, `vim.keymap.set` and autocommands; Ghostty directives. Neovim plugins that load lazily can still change options after `nvim.lua` runs; confirm the effective value with `:verbose set` and use an `after/` plugin file for a setting a plugin keeps resetting. An error in `nvim.lua` surfaces at startup instead of being ignored.

Earlier versions of this repository sourced `$HOME/.zshrc.local` and `$HOME/.bashrc.local`; those files are no longer read. Merge their contents into `shell.sh` by hand if both exist, or copy them with:

```sh
mkdir -p "$HOME/.config/dotfiles/local"
for f in "$HOME/.zshrc.local" "$HOME/.bashrc.local"; do
    if [ -f "$f" ]; then cat "$f" >> "$HOME/.config/dotfiles/local/shell.sh"; fi
done
```

Editing the linked files under `~/.dotfiles` is not an override: it makes the checkout dirty and stops unattended updates. Change this repository for anything it should own, and keep machine-specific settings in these three files.

## Contents

- `initialize.sh` / `maintain.sh` — the two public entrypoints.
- `shell/` — zsh, bash and shared shell settings.
- `config/` — Ghostty and Neovim settings.
- `Brewfile` — macOS apps and CLI dependencies.
- `scripts/install-tools.sh` / `scripts/macos-defaults.sh` — initialization helpers.
- `scripts/scheduler.sh` — internal native scheduler backend.

## Test

```sh
sh scripts/test-initialize.sh
sh scripts/test-maintain.sh
sh scripts/test-scheduler.sh
sh scripts/test-install-tools.sh
sh scripts/test-local-overrides.sh
sh scripts/test-shell.sh
sh scripts/test-gjcdev.sh
nvim --headless -u NONE -l scripts/test-nvim.lua
```

Tests use temporary Git repositories and mock both operating systems, package managers, preference/power writes and scheduler commands. They do not install packages, register real jobs or change host preferences. The shell suite requires Python 3, Bash, Zsh and a C compiler (`cc`) for its process argument probe. The GJC update suite uses Python 3, Git and Node.js with a local remote and a stub Bun. GitHub Actions runs all eight suites on Ubuntu 24.04 and macOS for pull requests and main updates, using a SHA-256-verified Neovim 0.12.4 release. CI installs test dependencies only; it never runs product initialization against the runner's real HOME.
