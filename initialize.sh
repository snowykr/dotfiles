#!/bin/sh
set -eu

repo=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
mode=auto
dry_run=0
with_brew=0
with_macos=1
with_tools=1
with_gjcdev=0
with_auto_update=0

usage() {
    printf 'Usage: %s [--dry-run] [--shell auto|zsh|bash] [--no-packages] [--gjcdev] [--homebrew] [--no-macos] [--auto-update]\n' "$0"
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --dry-run) dry_run=1 ;;
        --shell)
            [ "$#" -ge 2 ] || { usage >&2; exit 2; }
            mode=$2
            shift ;;
        --no-packages) with_tools=0 ;;
        --gjcdev) with_gjcdev=1 ;;
        --homebrew) with_brew=1 ;;
        --no-macos) with_macos=0 ;;
        --auto-update) with_auto_update=1 ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done

if [ "$with_gjcdev" -eq 1 ] && [ "$with_tools" -eq 0 ]; then
    printf '%s\n' '--gjcdev cannot be combined with --no-packages' >&2
    exit 2
fi

os=$(uname -s)
case "$os" in
    Darwin) default_shell=zsh ;;
    Linux) default_shell=bash; with_macos=0 ;;
    *) printf 'Unsupported OS: %s\n' "$os" >&2; exit 2 ;;
esac

case "$mode" in
    auto) mode=$default_shell ;;
    zsh|bash) ;;
    *) usage >&2; exit 2 ;;
esac

if [ "$with_brew" -eq 1 ]; then
    [ "$os" = Darwin ] || { printf 'Homebrew app installation requires macOS\n' >&2; exit 2; }
    command -v brew >/dev/null 2>&1 || {
        printf 'Homebrew missing: install it from https://brew.sh/ before --homebrew\n' >&2
        exit 1
    }
fi
config_dir=${XDG_CONFIG_HOME:-$HOME/.config}
case "$config_dir" in
    /*) ;;
    *) printf 'XDG_CONFIG_HOME must be an absolute path\n' >&2; exit 2 ;;
esac
# A later link/backup must not move or hide GJC, or write inside its checkout.
# Compare every component before following symlinks, including missing parents.
check_gjc_overlap() {
    [ "$with_gjcdev" -eq 1 ] || return 0
    [ -n "${gjcdev_physical:-}" ] || return 0
    left=$1 right=$gjcdev_physical
    if [ "$os" = Darwin ]; then
        left=$(printf '%s' "$left" | LC_ALL=C tr '[:upper:]' '[:lower:]')
        right=$(printf '%s' "$right" | LC_ALL=C tr '[:upper:]' '[:lower:]')
    fi
    case "$left/" in
        "$right/"*) printf 'GJC checkout contains %s\n' "$destination" >&2; exit 2 ;;
    esac
    if [ "$2" = final ]; then
        case "$right/" in
            "$left/"*) printf 'GJC checkout overlaps %s\n' "$destination" >&2; exit 2 ;;
        esac
    fi
}

# Resolve parents only: the final component may already be our correct symlink.
# Walk even missing parents without creating them, before any setup side effects.
validate_destination() (
    destination=$1
    case "$destination" in
        /*) ;;
        *) printf 'Destination must be absolute: %s\n' "$destination" >&2; exit 2 ;;
    esac
    case "$destination" in
        *'
'*|*"$(printf '\r')"*|*/../*|*/..)
            printf 'Invalid destination path: %s\n' "$destination" >&2; exit 2 ;;
    esac
    remaining=${destination#/}
    links=0
    physical=/
    while [ "${remaining#*/}" != "$remaining" ]; do
        component=${remaining%%/*}
        remaining=${remaining#*/}
        case "$component" in ''|.) continue ;; esac
        candidate=${physical%/}/$component
        check_gjc_overlap "$candidate" parent
        if [ "${2:-}" = gjcdev ] && [ -L "$candidate" ]; then
            # Inspect intermediate components of the link target too. pwd -P alone
            # would hide a traversal through a link that setup later replaces.
            links=$((links + 1))
            [ "$links" -le 40 ] && [ -d "$candidate" ] || {
                printf 'Invalid GJC checkout parent: %s\n' "$candidate" >&2; exit 2
            }
            for managed in "$HOME/.${mode}rc" "$config_dir/nvim" "$config_dir/ghostty/config"; do
                if [ -L "$managed" ] && [ "$candidate" -ef "$managed" ]; then
                    printf 'GJC checkout traverses managed symlink: %s\n' "$managed" >&2
                    exit 2
                fi
            done
            link_target=$(readlink "$candidate") || exit 2
            case "$link_target" in /*) physical=/ ;; esac
            remaining=$link_target/$remaining
            continue
        fi
        if [ -e "$candidate" ] || [ -L "$candidate" ]; then
            physical=$(CDPATH='' cd -- "$candidate" && pwd -P && printf '.') || {
                printf 'Cannot resolve destination parent: %s\n' "$candidate" >&2
                exit 2
            }
            # Preserve trailing newlines from pwd until path validation.
            physical=${physical%?}
            physical=${physical%?}
            case "$physical" in
                *'
'*|*"$(printf '\r')"*) printf 'Invalid physical parent path\n' >&2; exit 2 ;;
            esac
        else
            physical=$candidate
        fi
        case "$physical" in
            "$repo"|"$repo"/*) printf 'Destination overlaps checkout: %s\n' "$destination" >&2; exit 2 ;;
        esac
    done
    case "${physical%/}/$remaining" in
        "$repo"|"$repo"/*) printf 'Destination overlaps checkout: %s\n' "$destination" >&2; exit 2 ;;
    esac
    # Moving a real destination directory also moves every source below it.
    # Moving a final symlink moves only the link, so its referent stays untouched.
    if [ ! -L "$destination" ] && [ -d "$destination" ]; then
        case "$repo/" in
            "${physical%/}/$remaining/"*)
                printf 'Destination contains checkout: %s\n' "$destination" >&2
                exit 2 ;;
        esac
    fi
    if [ "${2:-}" = gjcdev ]; then
        printf '%s\n' "${physical%/}/$remaining"
    else
        check_gjc_overlap "${physical%/}/$remaining" final
    fi
)
gjcdev_physical=
if [ "$with_gjcdev" -eq 1 ]; then
    gjcdev_checkout=${GJCDEV_REPO:-$HOME/gjc-upstream-dev}
    while :; do
        case "$gjcdev_checkout" in
            /) printf 'GJC checkout cannot be the filesystem root\n' >&2; exit 2 ;;
            */) gjcdev_checkout=${gjcdev_checkout%/} ;;
            */.) gjcdev_checkout=${gjcdev_checkout%.} ;;
            *) break ;;
        esac
    done
    gjcdev_physical=$(validate_destination "$gjcdev_checkout" gjcdev)
fi
validate_destination "$HOME/.${mode}rc"
validate_destination "$config_dir/nvim"
if [ "$os" = Darwin ]; then
    validate_destination "$config_dir/ghostty/config"
fi
validate_destination "$HOME/.dotfiles-backups/entry"
printf 'Platform: %s; shell config: %s\n' "$os" "$mode"

if [ "$with_tools" -eq 1 ]; then
    if [ "$dry_run" -eq 1 ]; then
        "$repo/scripts/install-tools.sh" --dry-run
    else
        "$repo/scripts/install-tools.sh"
    fi
fi

if [ "$with_gjcdev" -eq 1 ]; then
    update_script="$repo/scripts/update-gjcdev.mjs"
    if [ -x "$HOME/.bun/bin/bun" ]; then PATH="$PATH:$HOME/.bun/bin"; fi
    if ! command -v bun >/dev/null 2>&1; then
        printf 'Install: npm install -g bun\n'
        [ "$dry_run" -eq 1 ] || npm install -g bun
    fi
    if [ "$dry_run" -eq 1 ]; then
        printf 'Would run: bun %s %s\n' "$update_script" "$gjcdev_checkout"
    else
        command -v bun >/dev/null 2>&1 || {
            printf 'Bun is still unavailable. Check the npm global bin directory on PATH.\n' >&2
            exit 1
        }
        bun "$update_script" "$gjcdev_checkout"
    fi
fi

configure_git() {
    key=$1 desired=$2
    current=$(git config --global --get "$key" || :)
    if [ "$current" != "$desired" ]; then
        printf 'Git config: %s -> %s\n' "$key" "$desired"
        [ "$dry_run" -eq 1 ] || git config --global "$key" "$desired"
    fi
}
configure_git user.name snowykr
configure_git user.email jun.koo@snowy.kr

backup_dir="$HOME/.dotfiles-backups/$(date +%Y%m%d-%H%M%S)-$$"
backed_up=0

link_config() {
    source=$1
    destination=$2
    if [ -L "$destination" ] && [ "$(readlink "$destination")" = "$source" ]; then
        printf 'Already linked: %s\n' "$destination"
        return
    fi
    if [ -e "$destination" ] || [ -L "$destination" ]; then
        if [ "$backed_up" -eq 0 ]; then
            printf 'Backup directory: %s\n' "$backup_dir"
            if [ "$dry_run" -eq 0 ]; then mkdir -p "$backup_dir"; fi
            backed_up=1
        fi
        backup="$backup_dir/${destination#"$HOME"/}"
        printf 'Backup: %s -> %s\n' "$destination" "$backup"
        if [ "$dry_run" -eq 0 ]; then
            mkdir -p "$(dirname "$backup")"
            mv "$destination" "$backup"
        fi
    fi
    printf 'Link: %s -> %s\n' "$destination" "$source"
    if [ "$dry_run" -eq 0 ]; then
        mkdir -p "$(dirname "$destination")"
        ln -s "$source" "$destination"
    fi
}

case "$mode" in
    zsh) link_config "$repo/shell/zshrc" "$HOME/.zshrc" ;;
    bash) link_config "$repo/shell/bashrc" "$HOME/.bashrc" ;;
esac
link_config "$repo/config/nvim" "$config_dir/nvim"
if [ "$os" = Darwin ]; then
    link_config "$repo/config/ghostty/config" "$config_dir/ghostty/config"
fi

if [ "$with_brew" -eq 1 ]; then
    if [ "$dry_run" -eq 1 ]; then
        printf 'Would run: HOMEBREW_NO_ASK=1 brew bundle --file %s/Brewfile\n' "$repo"
    else
        HOMEBREW_NO_ASK=1 brew bundle --file "$repo/Brewfile"
    fi
fi
if [ "$with_macos" -eq 1 ]; then
    if [ "$dry_run" -eq 1 ]; then
        "$repo/scripts/macos-defaults.sh" --dry-run
    else
        "$repo/scripts/macos-defaults.sh"
    fi
fi

# Registration is the only maintenance operation performed during initialization.
if [ "$with_auto_update" -eq 1 ]; then
    if [ "$dry_run" -eq 1 ]; then
        /bin/sh "$repo/maintain.sh" enable --dry-run
    else
        /bin/sh "$repo/maintain.sh" enable
    fi
fi
