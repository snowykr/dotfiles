#!/bin/sh
set -eu
unset GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS XDG_CONFIG_HOME
GIT_CONFIG_NOSYSTEM=1
export GIT_CONFIG_NOSYSTEM
repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT HUP INT TERM

# Mock both platforms, power settings and preference writes: never modify the host.
mkdir -p "$root/mac/.config/nvim" "$root/mac/.config/ghostty" "$root/linux/.config/nvim" "$root/linux/.config/ghostty" "$root/stubs"
printf '#!/bin/sh\nprintf "%%s\\n" "$MOCK_OS"\n' > "$root/stubs/uname"
printf '#!/bin/sh\nif [ "$1" = read ]; then\n    case "$2 $3" in\n        "-g AppleInterfaceStyle") if [ "${MOCK_APPLIED:-0}" = 1 ]; then echo Dark; else echo Light; fi;;\n        "-g AppleInterfaceStyleSwitchesAutomatically"|"-g AppleAccentColor"|"-g AppleHighlightColor"|"-g AppleReduceDesktopTinting")\n            [ "${MOCK_APPLIED:-0}" = 1 ] && exit 1\n            echo 1;;\n        "com.apple.menuextra.clock IsAnalog"|"com.apple.menuextra.clock ShowAMPM")\n            [ "${MOCK_CLOCK_UNSET:-0}" != 1 ] || exit 1\n            if [ "${MOCK_CLOCK_APPLIED:-${MOCK_APPLIED:-0}}" = 1 ]; then echo 0; else echo 1; fi;;\n        "com.apple.menuextra.clock Show24Hour"|"com.apple.menuextra.clock ShowSeconds")\n            [ "${MOCK_CLOCK_UNSET:-0}" != 1 ] || exit 1\n            if [ "${MOCK_CLOCK_APPLIED:-${MOCK_APPLIED:-0}}" = 1 ]; then echo 1; else echo 0; fi;;\n        "com.apple.dock autohide") echo 1;;\n        "com.apple.dock autohide-delay") echo 0;;\n        "com.apple.dock autohide-time-modifier") echo 0.5;;\n        "com.apple.dock tilesize") if [ "${MOCK_APPLIED:-0}" = 1 ]; then echo 44; else echo 20; fi;;\n        "com.apple.dock show-recents") echo 0;;\n        "com.apple.finder ShowPathbar") echo 1;;\n        "-g AppleShowAllExtensions") echo 1;;\n        *) exit 1;;\n    esac\nelse\n    printf "%%s\\n" "$*" >> "$TEST_LOG"\nfi\n' > "$root/stubs/defaults"
cat > "$root/stubs/id" <<'ID_STUB'
#!/bin/sh
[ "$1" = -un ] || exit 2
[ "${MOCK_ID_FAIL:-0}" = 0 ] || exit 2
printf "fixture-user\n"
ID_STUB
cat > "$root/stubs/pgrep" <<'PGREP_STUB'
#!/bin/sh
[ "$1 $2 $3" = "-u fixture-user -x" ] || exit 2
[ -z "${PROCESS_LOG:-}" ] || printf "check %s\n" "$4" >> "$PROCESS_LOG"
exit "${MOCK_PGREP_STATUS:-0}"
PGREP_STUB
cat > "$root/stubs/killall" <<'KILLALL_STUB'
#!/bin/sh
[ "$1 $2" = "-u fixture-user" ] || exit 2
printf "restart %s\n" "$3" >> "$TEST_LOG"
exit "${MOCK_KILLALL_STATUS:-0}"
KILLALL_STUB
printf '#!/bin/sh\n[ "${HOMEBREW_NO_ASK:-}" = 1 ] || exit 1\nprintf "brew %%s\\n" "$*" >> "$TEST_LOG"\n' > "$root/stubs/brew"
printf '%s\n' '#!/bin/sh
[ "$1 $2" = "-g custom" ] || exit 2
[ "${MOCK_PMSET_FAIL:-0}" = 0 ] || exit 1
timer=60
[ "${MOCK_POWER_APPLIED:-${MOCK_APPLIED:-0}}" != 1 ] || timer=0
if [ "${MOCK_POWER_PROFILE:-both}" != ac-only ]; then
    printf "Battery Power:\n sleep %s\n displaysleep %s\n disksleep 0\n" "${MOCK_BATTERY_SLEEP:-$timer}" "${MOCK_BATTERY_DISPLAY:-$timer}"
fi
printf "AC Power:\n sleep %s\n displaysleep %s\n disksleep 0\n" "${MOCK_AC_SLEEP:-$timer}" "${MOCK_AC_DISPLAY:-$timer}"
if [ "${MOCK_POWER_PROFILE:-both}" = ups ]; then
    printf "UPS Power:\n sleep %s\n displaysleep %s\n disksleep 0\n" "${MOCK_UPS_SLEEP:-$timer}" "${MOCK_UPS_DISPLAY:-$timer}"
fi
' > "$root/stubs/pmset"
printf '%s\n' '#!/bin/sh
printf "sudo %s\n" "$*" >> "$TEST_LOG"
[ "${MOCK_SUDO_FAIL:-0}" = 0 ]
' > "$root/stubs/sudo"
chmod +x "$root/stubs/id" "$root/stubs/pgrep" "$root/stubs/uname" "$root/stubs/defaults" "$root/stubs/killall" "$root/stubs/brew" "$root/stubs/pmset" "$root/stubs/sudo"
PATH="$root/stubs:$PATH"
TEST_LOG="$root/preferences"
MOCK_OS=Darwin
export PATH TEST_LOG MOCK_OS

printf 'previous zsh\n' > "$root/mac/.zshrc"
printf 'local nvim\n' > "$root/mac/.config/nvim/local.txt"
printf 'old ghostty\n' > "$root/mac/.config/ghostty/config"
printf 'previous bash\n' > "$root/linux/.bashrc"
printf 'linux ghostty\n' > "$root/linux/.config/ghostty/config"

# OS defaults override the login shell; previews must not mutate anything.
HOME="$root/mac" SHELL=/bin/bash "$repo/initialize.sh" --dry-run --no-packages > "$root/dry-run"
[ ! -e "$root/mac/.dotfiles-backups" ]
[ ! -e "$root/mac/.gitconfig" ]
[ ! -L "$root/mac/.zshrc" ]
[ ! -e "$root/preferences" ]
HOME="$root/mac" SHELL=/bin/bash "$repo/initialize.sh" --no-packages > "$root/installed"
[ "$(HOME="$root/mac" git config --global --get user.name)" = snowykr ]
[ "$(HOME="$root/mac" git config --global --get user.email)" = jun.koo@snowy.kr ]
[ "$(readlink "$root/mac/.zshrc")" = "$repo/shell/zshrc" ]
[ ! -e "$root/mac/.bashrc" ]
[ "$(readlink "$root/mac/.config/nvim")" = "$repo/config/nvim" ]
[ "$(readlink "$root/mac/.config/ghostty/config")" = "$repo/config/ghostty/config" ]
[ "$(cat "$root/preferences")" = 'sudo pmset -a sleep 0 displaysleep 0
write -g AppleInterfaceStyle -string Dark
delete -g AppleInterfaceStyleSwitchesAutomatically
delete -g AppleAccentColor
delete -g AppleHighlightColor
delete -g AppleReduceDesktopTinting
write com.apple.menuextra.clock IsAnalog -bool false
write com.apple.menuextra.clock Show24Hour -bool true
write com.apple.menuextra.clock ShowAMPM -bool false
write com.apple.menuextra.clock ShowSeconds -bool true
write com.apple.dock tilesize -int 44
restart Dock
restart ControlCenter' ]
set -- "$root/mac"/.dotfiles-backups/*
[ "$#" -eq 1 ]
[ "$(cat "$1/.zshrc")" = 'previous zsh' ]
[ "$(cat "$1/.config/nvim/local.txt")" = 'local nvim' ]
[ "$(cat "$1/.config/ghostty/config")" = 'old ghostty' ]

# An absolute XDG config root outside HOME owns both editor targets and backups.
custom_home="$root/custom-xdg-home"
custom_config="$root/custom-xdg-config"
mkdir -p "$custom_home" "$custom_config/nvim" "$custom_config/ghostty"
printf 'custom nvim\n' > "$custom_config/nvim/local.txt"
printf 'custom ghostty\n' > "$custom_config/ghostty/config"
MOCK_OS=Darwin TEST_LOG="$root/custom-xdg-preferences" HOME="$custom_home" XDG_CONFIG_HOME="$custom_config" SHELL=/bin/bash "$repo/initialize.sh" --no-packages > "$root/custom-xdg-run"
[ "$(readlink "$custom_config/nvim")" = "$repo/config/nvim" ]
[ "$(readlink "$custom_config/ghostty/config")" = "$repo/config/ghostty/config" ]
[ ! -e "$custom_home/.config" ]
set -- "$custom_home"/.dotfiles-backups/*
[ "$#" -eq 1 ]
[ "$(cat "$1$custom_config/nvim/local.txt")" = 'custom nvim' ]
[ "$(cat "$1$custom_config/ghostty/config")" = 'custom ghostty' ]

MOCK_APPLIED=1 TEST_LOG="$root/unchanged" HOME="$root/mac" SHELL=/bin/fish "$repo/initialize.sh" --no-packages > "$root/rerun"
set -- "$root/mac"/.dotfiles-backups/*
[ "$#" -eq 1 ]
[ ! -e "$root/unchanged" ]

MOCK_OS=Linux TEST_LOG="$root/linux-preferences" HOME="$root/linux" SHELL=/bin/zsh "$repo/initialize.sh" --dry-run --no-packages > "$root/linux-preview"
[ ! -L "$root/linux/.bashrc" ]
[ ! -e "$root/linux/.gitconfig" ]
MOCK_OS=Linux TEST_LOG="$root/linux-preferences" HOME="$root/linux" SHELL=/bin/zsh "$repo/initialize.sh" --no-packages > "$root/linux-run"
[ "$(readlink "$root/linux/.bashrc")" = "$repo/shell/bashrc" ]
[ "$(readlink "$root/linux/.config/nvim")" = "$repo/config/nvim" ]
[ ! -e "$root/linux/.zshrc" ]
[ ! -e "$root/linux-preferences" ]
[ "$(cat "$root/linux/.config/ghostty/config")" = 'linux ghostty' ]
MOCK_OS=Linux HOME="$root/linux" SHELL= "$repo/initialize.sh" --no-packages > "$root/linux-rerun"
set -- "$root/linux"/.dotfiles-backups/*
[ "$#" -eq 1 ]
[ "$(cat "$1/.bashrc")" = 'previous bash' ]

# Explicit shell selection and macOS opt-out remain available.
mkdir -p "$root/override" "$root/linux-zsh"
TEST_LOG="$root/opt-out-prefs" HOME="$root/override" "$repo/initialize.sh" --shell bash --no-macos --no-packages > "$root/override-run"
[ "$(readlink "$root/override/.bashrc")" = "$repo/shell/bashrc" ]
[ ! -e "$root/override/.zshrc" ]
[ ! -e "$root/opt-out-prefs" ]
MOCK_OS=Linux HOME="$root/linux-zsh" "$repo/initialize.sh" --shell zsh --no-packages > "$root/linux-zsh-run"
[ "$(readlink "$root/linux-zsh/.zshrc")" = "$repo/shell/zshrc" ]
TEST_LOG="$root/brew-preview-log" HOME="$root/apps" "$repo/initialize.sh" --homebrew --no-macos --dry-run --no-packages > "$root/apps-preview"
grep -Fx "Would run: HOMEBREW_NO_ASK=1 brew bundle --file $repo/Brewfile" "$root/apps-preview"
[ ! -e "$root/brew-preview-log" ]
[ ! -e "$root/apps" ]
mkdir -p "$root/apps"
TEST_LOG="$root/brew-log" HOME="$root/apps" "$repo/initialize.sh" --homebrew --no-macos --no-packages > "$root/apps-run"
[ "$(cat "$root/brew-log")" = "brew bundle --file $repo/Brewfile" ]

# Isolate GJC opt-in from editor preflight and real package managers.
(
    export HOME="$root/dev home" MOCK_OS=Linux GJCDEV_REPO="$root/custom checkout"
    setup="$root/dev setup"
    mkdir -p "$setup/scripts" "$setup/shell" "$setup/config/nvim" "$HOME"
    cp "$repo/initialize.sh" "$setup/"
    printf '#!/bin/sh\nexit 0\n' > "$setup/scripts/install-tools.sh"
    touch "$setup/scripts/update-gjcdev.mjs" "$setup/shell/bashrc"
    printf '%s\n' '#!/bin/sh' 'printf "%s\\n" "$@" >> "$HOME/calls"' > "$setup/bun"
    chmod +x "$setup/bun" "$setup/scripts/install-tools.sh"
    mv "$setup/bun" "$setup/bun-package"
    printf '%s\n' '#!/bin/sh' '[ "$*" = "install -g bun" ] || exit 1' \
        'mv "${0%/*}/bun-package" "${0%/*}/bun"' > "$setup/npm"
    chmod +x "$setup/npm"
    for tool in uname dirname git date mkdir mv ln readlink cat tr; do
        ln -s "$(command -v "$tool")" "$setup/$tool"
    done
    PATH="$setup"
    if "$setup/initialize.sh" --gjcdev --no-packages; then exit 1; fi
    mkdir -p "$HOME/.config/nvim"
    ln -s "$HOME/.config" "$root/alias-config"
    for dest in "$HOME/.config/nvim/dev" "$root/alias-config/nvim/dev" "$setup/dev" "$HOME/../ambiguous"; do
        if GJCDEV_REPO="$dest" "$setup/initialize.sh" --gjcdev; then exit 1; fi
    done
    for suffix in '' '/' '/.' '/.//'; do
        if XDG_CONFIG_HOME="$GJCDEV_REPO/config" GJCDEV_REPO="$GJCDEV_REPO$suffix" "$setup/initialize.sh" --gjcdev; then exit 1; fi
    done
    mv "$HOME/.config/nvim" "$root/external nvim"
    ln -s "$root/external nvim" "$HOME/.config/nvim"
    mkdir "$root/external nvim/subdir"
    ln -s "$HOME/.config/nvim/subdir" "$root/nested-alias"
    if GJCDEV_REPO="$root/nested-alias/dev" "$setup/initialize.sh" --gjcdev; then exit 1; fi
    if GJCDEV_REPO="$root/alias-config/nvim/dev" "$setup/initialize.sh" --gjcdev; then exit 1; fi
    if MOCK_OS=Darwin GJCDEV_REPO="$HOME/.config/GHOSTTY/CONFIG/dev" "$setup/initialize.sh" --gjcdev --no-macos; then exit 1; fi
    "$setup/initialize.sh" --gjcdev --dry-run
    [ ! -e "$HOME/calls" ] && [ ! -e "$HOME/.gitconfig" ] || exit 1
    "$setup/initialize.sh"
    [ ! -e "$HOME/calls" ] && [ ! -e "$setup/bun" ] || exit 1
    "$setup/initialize.sh" --gjcdev
    physical=$(CDPATH='' cd -- "$setup" && pwd -P)
    [ "$(cat "$HOME/calls")" = "$physical/scripts/update-gjcdev.mjs
$GJCDEV_REPO" ]
)

# Invalid requests and unsupported platforms fail before changing HOME.
if HOME="$root/invalid" "$repo/initialize.sh" --shell fish --no-packages > "$root/error" 2>&1; then
    printf 'Invalid shell override should fail\n' >&2
    exit 1
fi
if MOCK_OS=FreeBSD HOME="$root/invalid" "$repo/initialize.sh" --no-packages > "$root/error" 2>&1; then
    printf 'Unsupported OS should fail\n' >&2
    exit 1
fi
if MOCK_OS=Linux HOME="$root/invalid" "$repo/initialize.sh" --homebrew --no-packages > "$root/error" 2>&1; then
    printf 'Homebrew apps on Linux should fail\n' >&2
    exit 1
fi
[ ! -e "$root/invalid" ]
if MOCK_OS=Darwin HOME="$root/relative-xdg-home" XDG_CONFIG_HOME=relative-config "$repo/initialize.sh" --no-packages > "$root/error" 2>&1; then
    printf 'Relative XDG_CONFIG_HOME should fail\n' >&2
    exit 1
fi
[ ! -e "$root/relative-xdg-home" ]

# Reject unsafe physical parents before invoking packages or Git, even in previews.
safety_repo="$root/safety repo"
safety_bin="$root/safety-bin"
mkdir -p "$safety_repo/scripts" "$safety_repo/config/nvim" "$safety_repo/config/ghostty" "$safety_repo/shell" "$safety_bin"
cp "$repo/initialize.sh" "$safety_repo/initialize.sh"
printf 'source sentinel\n' > "$safety_repo/config/nvim/sentinel"
printf 'ghostty sentinel\n' > "$safety_repo/config/ghostty/config"
cat > "$safety_repo/scripts/install-tools.sh" <<'PACKAGE_STUB'
#!/bin/sh
printf "package %s\n" "$*" >> "$SAFETY_LOG"
PACKAGE_STUB
cat > "$safety_bin/git" <<'GIT_STUB'
#!/bin/sh
printf "git %s\n" "$*" >> "$SAFETY_LOG"
GIT_STUB
chmod +x "$safety_repo/scripts/install-tools.sh" "$safety_bin/git"
for scenario in direct ancestor missing-parent home backup ghostty dangling file dotdot newline cr; do
    for preview in real dry; do
        safety_home="$root/safety $scenario $preview"
        mkdir -p "$safety_home"
        safety_config="$safety_home/.config"
        case "$scenario" in
            direct) safety_config="$safety_repo/config" ;;
            ancestor) ln -s "$safety_repo/config" "$safety_config" ;;
            missing-parent) safety_config="$safety_repo/missing/parents" ;;
            home) safety_home="$safety_repo" ;;
            backup) ln -s "$safety_repo/config" "$safety_home/.dotfiles-backups" ;;
            ghostty)
                mkdir -p "$safety_config"
                ln -s "$safety_repo/config/ghostty" "$safety_config/ghostty" ;;
            dangling) ln -s "$root/no-such-parent" "$safety_config" ;;
            file) printf 'not a directory\n' > "$safety_config" ;;
            dotdot) safety_config="$safety_home/../other" ;;
            newline) safety_config="$safety_home/line
break" ;;
            cr) safety_config="$safety_home/$(printf '\r')" ;;
        esac
        set --
        [ "$preview" != dry ] || set -- --dry-run
        safety_log="$root/safety-$scenario-$preview-log"
        if PATH="$safety_bin:$PATH" SAFETY_LOG="$safety_log" HOME="$safety_home" XDG_CONFIG_HOME="$safety_config" "$safety_repo/initialize.sh" --no-macos "$@" > "$root/safety-result" 2>&1; then
            printf 'Unsafe %s destination accepted (%s)\n' "$scenario" "$preview" >&2
            exit 1
        fi
        [ ! -e "$safety_log" ]
        [ ! -e "$safety_home/.gitconfig" ]
        [ ! -e "$safety_home/.zshrc" ]
        [ ! -e "$safety_repo/missing" ]
        [ ! -L "$safety_repo/config/nvim" ]
        [ ! -L "$safety_repo/config/ghostty/config" ]
        [ "$(cat "$safety_repo/config/nvim/sentinel")" = 'source sentinel' ]
        [ "$(cat "$safety_repo/config/ghostty/config")" = 'ghostty sentinel' ]
    done
done
# A real destination containing the checkout must not move the source into backup.
for scenario in direct alias-parent; do
    for preview in real dry; do
        reverse_home="$root/reverse-$scenario-$preview-home"
        mkdir -p "$reverse_home"
        reverse_config="$reverse_home/.config"
        if [ "$scenario" = alias-parent ]; then
            reverse_config="$root/reverse-$scenario-$preview-physical"
            mkdir -p "$reverse_config"
            ln -s "$reverse_config" "$reverse_home/.config"
        fi
        mkdir -p "$reverse_config/nvim"
        cp -R "$safety_repo" "$reverse_config/nvim/dotfiles"
        reverse_repo="$reverse_config/nvim/dotfiles"
        printf 'user file\n' > "$reverse_config/nvim/user-file"
        set --
        [ "$preview" != dry ] || set -- --dry-run
        reverse_log="$root/reverse-$scenario-$preview-log"
        if MOCK_OS=Darwin PATH="$safety_bin:$PATH" SAFETY_LOG="$reverse_log" HOME="$reverse_home" XDG_CONFIG_HOME="$reverse_home/.config" "$reverse_repo/initialize.sh" --no-macos "$@" > "$root/reverse-result" 2>&1; then
            printf 'Destination containing checkout accepted (%s %s)\n' "$scenario" "$preview" >&2
            exit 1
        fi
        grep -F 'Destination contains checkout:' "$root/reverse-result"
        [ ! -e "$reverse_log" ]
        [ ! -e "$reverse_home/.gitconfig" ]
        [ ! -e "$reverse_home/.zshrc" ]
        [ ! -e "$reverse_home/.dotfiles-backups" ]
        [ ! -L "$reverse_config/nvim" ]
        [ "$(cat "$reverse_config/nvim/user-file")" = 'user file' ]
        cmp "$repo/initialize.sh" "$reverse_repo/initialize.sh"
        [ "$(cat "$reverse_repo/config/nvim/sentinel")" = 'source sentinel' ]
    done
done
# A final symlink to a source ancestor is safe to back up: its referent stays put.
reverse_home="$root/reverse-safe-home"
reverse_container="$root/reverse-safe-container"
mkdir -p "$reverse_home/.config" "$reverse_container"
cp -R "$safety_repo" "$reverse_container/dotfiles"
reverse_repo=$(CDPATH='' cd -- "$reverse_container/dotfiles" && pwd -P)
ln -s "$reverse_container" "$reverse_home/.config/nvim"
MOCK_OS=Darwin HOME="$reverse_home" "$reverse_repo/initialize.sh" --no-packages --no-macos > "$root/reverse-safe-result"
[ "$(readlink "$reverse_home/.config/nvim")" = "$reverse_repo/config/nvim" ]
[ "$(cat "$reverse_repo/config/nvim/sentinel")" = 'source sentinel' ]
set -- "$reverse_home/.dotfiles-backups"/*/.config/nvim
[ "$#" -eq 1 ] && [ "$(readlink "$1")" = "$reverse_container" ]
MOCK_OS=Darwin HOME="$reverse_home" "$reverse_repo/initialize.sh" --no-packages --no-macos > "$root/reverse-safe-rerun"

# Safe ancestor symlinks and missing parents with spaces remain supported.
mkdir -p "$root/safe physical" "$root/safe home"
ln -s "$root/safe physical" "$root/safe home/.config"
HOME="$root/safe home" XDG_CONFIG_HOME="$root/safe home/.config/new parents" "$repo/initialize.sh" --no-packages --no-macos > "$root/safe-result"
[ "$(readlink "$root/safe physical/new parents/nvim")" = "$repo/config/nvim" ]
HOME="$root/safe home" XDG_CONFIG_HOME="$root/safe home/.config/new parents" "$repo/initialize.sh" --no-packages --no-macos > "$root/safe-rerun"
[ ! -e "$root/safe home/.dotfiles-backups" ]

bash --noprofile -c '. "$1"; alias gmg >/dev/null; ! alias gm >/dev/null 2>&1' _ "$repo/shell/common.sh"
if command -v zsh >/dev/null 2>&1; then
    zsh -f -c 'source "$1"; alias gmg >/dev/null; ! alias gm >/dev/null 2>&1' _ "$repo/shell/common.sh"

    # A nonstandard prefix proves Java and plugin paths come from brew --prefix.
    mkdir -p "$root/shell-home/.local/bin" "$root/brew-prefix/opt/openjdk/bin" "$root/brew-prefix/opt/openjdk/include" "$root/brew-prefix/share/zsh-autosuggestions" "$root/brew-prefix/share/zsh-syntax-highlighting"
    ln -s "$repo/shell/zshrc" "$root/shell-home/.zshrc"
    printf '#!/bin/sh\n[ "$1" = --prefix ] || exit 1\nprintf "%%s\\n" "$TEST_BREW_PREFIX"\n' > "$root/shell-home/.local/bin/brew"
    # Prevent host-installed prompt/version managers from running in this test.
    for tool in starship pyenv rbenv; do
        printf '#!/bin/sh\nexit 0\n' > "$root/shell-home/.local/bin/$tool"
        chmod +x "$root/shell-home/.local/bin/$tool"
    done
    chmod +x "$root/shell-home/.local/bin/brew"
    printf 'DOTFILES_AUTOSUGGESTIONS_LOADED=1\n' > "$root/brew-prefix/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
    printf 'DOTFILES_HIGHLIGHTING_LOADED=1\n' > "$root/brew-prefix/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
    HOME="$root/shell-home" TEST_BREW_PREFIX="$root/brew-prefix" zsh -dfi -c '
        OSTYPE=darwin
        source "$HOME/.zshrc"
        [[ "$path[1]" == "$TEST_BREW_PREFIX/opt/openjdk/bin" ]] || exit 1
        [[ "$CPPFLAGS" == "-I$TEST_BREW_PREFIX/opt/openjdk/include" ]] || exit 1
        [[ "$DOTFILES_AUTOSUGGESTIONS_LOADED" == 1 && "$DOTFILES_HIGHLIGHTING_LOADED" == 1 ]] || exit 1
        alias gmg >/dev/null
    '
    HOME="$root/shell-home" TEST_BREW_PREFIX="$root/brew-prefix" zsh -dfi -c '
        OSTYPE=linux-gnu
        source "$HOME/.zshrc"
        [[ -z "${DOTFILES_AUTOSUGGESTIONS_LOADED:-}${DOTFILES_HIGHLIGHTING_LOADED:-}" ]] || exit 1
        alias gmg >/dev/null
    '
fi

# Power-only changes need sudo; previews and already configured profiles do not.
MOCK_APPLIED=1 MOCK_POWER_APPLIED=0 TEST_LOG="$root/power-preview-log" "$repo/scripts/macos-defaults.sh" --dry-run > "$root/power-preview"
[ ! -e "$root/power-preview-log" ]
[ "$(cat "$root/power-preview")" = 'Power: disable automatic system and display sleep on all power sources' ]
MOCK_APPLIED=1 MOCK_POWER_APPLIED=0 TEST_LOG="$root/power-log" "$repo/scripts/macos-defaults.sh" > "$root/power-result"
[ "$(cat "$root/power-log")" = 'sudo pmset -a sleep 0 displaysleep 0' ]

# Check each setting and power source independently, even if all others are zero.
for setting in MOCK_BATTERY_SLEEP MOCK_BATTERY_DISPLAY MOCK_AC_SLEEP MOCK_AC_DISPLAY; do
    env MOCK_APPLIED=1 "$setting=60" TEST_LOG="$root/$setting-log" "$repo/scripts/macos-defaults.sh" > "$root/$setting-result"
    [ "$(cat "$root/$setting-log")" = 'sudo pmset -a sleep 0 displaysleep 0' ]
done
MOCK_APPLIED=1 MOCK_POWER_PROFILE=ac-only TEST_LOG="$root/ac-only-log" "$repo/scripts/macos-defaults.sh" > "$root/ac-only-result"
[ ! -e "$root/ac-only-log" ]
MOCK_APPLIED=1 MOCK_POWER_PROFILE=ac-only MOCK_AC_DISPLAY=60 TEST_LOG="$root/ac-display-log" "$repo/scripts/macos-defaults.sh" > "$root/ac-display-result"
[ "$(cat "$root/ac-display-log")" = 'sudo pmset -a sleep 0 displaysleep 0' ]
MOCK_APPLIED=1 MOCK_POWER_PROFILE=ups MOCK_UPS_SLEEP=60 TEST_LOG="$root/ups-log" "$repo/scripts/macos-defaults.sh" > "$root/ups-result"
[ "$(cat "$root/ups-log")" = 'sudo pmset -a sleep 0 displaysleep 0' ]
MOCK_APPLIED=1 TEST_LOG="$root/power-unchanged-log" "$repo/scripts/macos-defaults.sh" > "$root/power-unchanged-result"
[ ! -e "$root/power-unchanged-log" ]

# Failure to read or apply power settings must stop, not silently skip the policy.
if MOCK_PMSET_FAIL=1 TEST_LOG="$root/power-read-fail-log" "$repo/scripts/macos-defaults.sh" > "$root/power-read-error" 2>&1; then
    printf 'Power read failure should fail\n' >&2
    exit 1
fi
[ ! -e "$root/power-read-fail-log" ]
if MOCK_SUDO_FAIL=1 TEST_LOG="$root/power-write-fail-log" "$repo/scripts/macos-defaults.sh" > "$root/power-write-error" 2>&1; then
    printf 'Power write failure should fail\n' >&2
    exit 1
fi
[ "$(cat "$root/power-write-fail-log")" = 'sudo pmset -a sleep 0 displaysleep 0' ]

# Clock-only changes refresh ControlCenter, without restarting Dock or Finder.
MOCK_APPLIED=1 MOCK_CLOCK_APPLIED=0 TEST_LOG="$root/clock-preview-log" "$repo/scripts/macos-defaults.sh" --dry-run > "$root/clock-preview"
[ ! -e "$root/clock-preview-log" ]
[ "$(cat "$root/clock-preview")" = 'com.apple.menuextra.clock IsAnalog: 1 -> false
com.apple.menuextra.clock Show24Hour: 0 -> true
com.apple.menuextra.clock ShowAMPM: 1 -> false
com.apple.menuextra.clock ShowSeconds: 0 -> true' ]
MOCK_APPLIED=1 MOCK_CLOCK_APPLIED=0 TEST_LOG="$root/clock-log" "$repo/scripts/macos-defaults.sh" > "$root/clock-result"
[ "$(cat "$root/clock-log")" = 'write com.apple.menuextra.clock IsAnalog -bool false
write com.apple.menuextra.clock Show24Hour -bool true
write com.apple.menuextra.clock ShowAMPM -bool false
write com.apple.menuextra.clock ShowSeconds -bool true
restart ControlCenter' ]
# Restart only changed, current-user services. Absence succeeds; lookup and
# signal errors propagate rather than being mistaken for an absent GUI session.
MOCK_APPLIED=1 MOCK_CLOCK_APPLIED=0 PROCESS_LOG="$root/active-processes" TEST_LOG="$root/active-log" "$repo/scripts/macos-defaults.sh" > "$root/active-result"
[ "$(cat "$root/active-processes")" = 'check ControlCenter' ]
[ "$(cat "$root/active-log")" = "$(cat "$root/clock-log")" ]
MOCK_APPLIED=1 MOCK_CLOCK_APPLIED=0 MOCK_PGREP_STATUS=1 PROCESS_LOG="$root/absent-processes" TEST_LOG="$root/absent-log" "$repo/scripts/macos-defaults.sh" > "$root/absent-result"
[ "$(cat "$root/absent-processes")" = 'check ControlCenter' ]
[ "$(cat "$root/absent-log")" = 'write com.apple.menuextra.clock IsAnalog -bool false
write com.apple.menuextra.clock Show24Hour -bool true
write com.apple.menuextra.clock ShowAMPM -bool false
write com.apple.menuextra.clock ShowSeconds -bool true' ]
for failure in MOCK_PGREP_STATUS=2 MOCK_KILLALL_STATUS=1 MOCK_ID_FAIL=1; do
    if env MOCK_APPLIED=1 MOCK_CLOCK_APPLIED=0 "$failure" TEST_LOG="$root/process-error-log" "$repo/scripts/macos-defaults.sh" > "$root/process-error" 2>&1; then
        printf 'Process failure should propagate: %s\n' "$failure" >&2
        exit 1
    fi
done
MOCK_APPLIED=1 MOCK_PGREP_STATUS=2 MOCK_ID_FAIL=1 PROCESS_LOG="$root/unchanged-processes" TEST_LOG="$root/no-restart-log" "$repo/scripts/macos-defaults.sh" > "$root/no-restart-result"
[ ! -e "$root/unchanged-processes" ]
[ ! -e "$root/no-restart-log" ]
MOCK_APPLIED=1 MOCK_CLOCK_APPLIED=0 MOCK_PGREP_STATUS=2 MOCK_ID_FAIL=1 PROCESS_LOG="$root/preview-processes" TEST_LOG="$root/no-restart-preview-log" "$repo/scripts/macos-defaults.sh" --dry-run > "$root/no-restart-preview"
[ ! -e "$root/preview-processes" ]
[ ! -e "$root/no-restart-preview-log" ]
# Missing keys must be written as well; applied settings produce no writes.
MOCK_APPLIED=1 MOCK_CLOCK_UNSET=1 TEST_LOG="$root/clock-unset-log" "$repo/scripts/macos-defaults.sh" > "$root/clock-unset-result"
[ "$(cat "$root/clock-unset-log")" = "$(cat "$root/clock-log")" ]
MOCK_APPLIED=1 TEST_LOG="$root/clock-unchanged-log" "$repo/scripts/macos-defaults.sh" > "$root/clock-unchanged-result"
[ ! -e "$root/clock-unchanged-log" ]

TEST_LOG="$root/prefs-preview-log" "$repo/scripts/macos-defaults.sh" --dry-run > "$root/prefs-preview"
[ ! -e "$root/prefs-preview-log" ]
if MOCK_OS=Linux "$repo/scripts/macos-defaults.sh" > "$root/error" 2>&1; then
    printf 'Standalone macOS preferences on Linux should fail\n' >&2
    exit 1
fi
# Initialization delegates registration only after successful setup.
fixture="$root/registration repo"
mkdir -p "$fixture/shell" "$fixture/config/nvim" "$fixture/config/ghostty" "$root/registration-home"
cp "$repo/initialize.sh" "$fixture/initialize.sh"
printf '%s\n' '#!/bin/sh
printf "maintain %s\n" "$*" >> "$REGISTRATION_LOG"
[ "${REGISTRATION_FAIL:-0}" = 0 ] || exit 1
if [ "${2:-}" != --dry-run ]; then printf "enabled\n" > "$REGISTRATION_STATE"; fi
' > "$fixture/maintain.sh"
REGISTRATION_STATE="$root/registration-state"
export REGISTRATION_STATE
# Neither first-run defaults nor previews require a native scheduler.
REGISTRATION_LOG="$root/default-preview-log" HOME="$root/default-preview-home" "$fixture/initialize.sh" --no-packages --no-macos --dry-run > "$root/default-preview"
[ ! -e "$root/default-preview-log" ] && [ ! -e "$root/default-preview-home" ]
REGISTRATION_LOG="$root/default-log" HOME="$root/registration-home" "$fixture/initialize.sh" --no-packages --no-macos > "$root/default-result"
[ ! -e "$root/default-log" ] && [ ! -e "$REGISTRATION_STATE" ]
REGISTRATION_LOG="$root/registration-log" HOME="$root/registration-home" "$fixture/initialize.sh" --no-packages --no-macos --auto-update > "$root/registration-result"
[ "$(cat "$root/registration-log")" = 'maintain enable' ]
[ "$(cat "$REGISTRATION_STATE")" = enabled ]
printf 'disabled\n' > "$REGISTRATION_STATE"
REGISTRATION_LOG="$root/registration-preview-log" HOME="$root/registration-home" "$fixture/initialize.sh" --no-packages --no-macos --auto-update --dry-run > "$root/registration-preview"
[ "$(cat "$root/registration-preview-log")" = 'maintain enable --dry-run' ]
[ "$(cat "$REGISTRATION_STATE")" = disabled ]
for existing_state in enabled disabled; do
    printf '%s\n' "$existing_state" > "$REGISTRATION_STATE"
    REGISTRATION_LOG="$root/rerun-$existing_state-log" HOME="$root/registration-home" "$fixture/initialize.sh" --no-packages --no-macos > "$root/rerun-$existing_state"
    [ ! -e "$root/rerun-$existing_state-log" ]
    [ "$(cat "$REGISTRATION_STATE")" = "$existing_state" ]
done
if REGISTRATION_FAIL=1 REGISTRATION_LOG="$root/registration-rejected-log" HOME="$root/registration-home" "$fixture/initialize.sh" --no-packages --no-macos --auto-update > "$root/registration-rejected" 2>&1; then
    printf 'Explicit registration failure should propagate\n' >&2
    exit 1
fi
[ "$(cat "$root/registration-rejected-log")" = 'maintain enable' ]
[ "$(cat "$REGISTRATION_STATE")" = disabled ]
if REGISTRATION_LOG="$root/obsolete-log" HOME="$root/obsolete-home" "$fixture/initialize.sh" --no-auto-update --no-packages --no-macos > "$root/obsolete-result" 2>&1; then
    printf 'Removed opt-out flag should be rejected\n' >&2
    exit 1
fi
[ ! -e "$root/obsolete-log" ] && [ ! -e "$root/obsolete-home" ]
REGISTRATION_LOG="$root/registration-disabled-log" HOME="$root/registration-home" "$fixture/initialize.sh" --no-packages --no-macos > "$root/registration-disabled"
[ ! -e "$root/registration-disabled-log" ]
if MOCK_OS=FreeBSD REGISTRATION_LOG="$root/registration-failed-log" HOME="$root/registration-home" "$fixture/initialize.sh" --no-packages --no-macos --auto-update > "$root/registration-error" 2>&1; then
    printf 'Unsupported initialization should fail\n' >&2
    exit 1
fi
[ ! -e "$root/registration-failed-log" ]
printf 'Initialization, backup, preferences and maintenance registration tests passed.\n'
