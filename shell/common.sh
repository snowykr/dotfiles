# Shared interactive shortcuts for bash and zsh.
alias h='cd "$HOME"'
alias hr='herdr'
alias c='clear'
alias ga='git add'
alias gaa='git add .'
alias gpo='git push -u origin'
alias gc='git commit -m'
alias gco='git checkout'
alias gmg='git merge'
alias gr='git rebase'
alias gb='git branch'
alias gba='git branch --all'
alias gbd='git branch -D'
alias gcp='git cherry-pick'
alias gd='git diff -w'
alias gu='git reset --soft HEAD~1'
alias gpr='git remote prune origin'
alias ff='git remote prune origin && git pull --ff-only'
alias grd='git fetch origin && git rebase origin/main'
alias gbb='git-switchbranch'
alias grc='git rebase --continue'
alias gra='git rebase --abort'
alias gpf='git push --force-with-lease'
alias ni='npm install'
alias nrb='npm run build'
alias nrd='npm run dev'
alias nrl='npm run lint'

if command -v eza >/dev/null 2>&1; then
    alias l='eza -lah'
else
    alias l='ls -lah'
fi

gs() {
    if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        git status
    elif command -v eza >/dev/null 2>&1; then
        eza
    else
        ls
    fi
}

mc() {
    [ "$#" -eq 1 ] || { printf 'Usage: mc directory\n' >&2; return 2; }
    mkdir -p -- "$1" && cd -- "$1"
}

kps() {
    [ "$#" -gt 0 ] || { printf 'Usage: kps port [port ...]\n' >&2; return 2; }
    for port in "$@"; do
        case "$port" in *[!0-9]*|'') printf 'Invalid port: %s\n' "$port" >&2; return 2 ;; esac
        lsof -nP -t -iTCP:"$port" -sTCP:LISTEN | while IFS= read -r pid; do
            printf 'Stopping listener %s on port %s\n' "$pid" "$port"
            kill -TERM "$pid"
        done
    done
}

# Resolve the updater while sourcing this file, not in the CLI's working directory.
if [ -n "${ZSH_VERSION:-}" ]; then
    _dotfiles_common=${(%):-%x}
else
    _dotfiles_common=${BASH_SOURCE[0]}
fi
case $_dotfiles_common in /*) ;; *) _dotfiles_common=$PWD/$_dotfiles_common ;; esac
_gjcdev_updater=${_dotfiles_common%/*}/../scripts/update-gjcdev.mjs
unset _dotfiles_common

gjcdev() {
    local repo cli
    if [ "${1:-}" = update ] && [ "$#" -ne 1 ]; then
        printf 'Usage: gjcdev update\n' >&2; return 2
    fi
    repo=${GJCDEV_REPO:-$HOME/gjc-upstream-dev}
    case "$repo" in
        */../*|*/..) printf 'GJCDEV_REPO must not contain .. components.\n' >&2; return 2 ;;
        /*) ;;
        *) printf 'GJCDEV_REPO must be an absolute path: %s\n' "$repo" >&2; return 2 ;;
    esac
    if ! command -v bun >/dev/null 2>&1; then
        printf 'Bun is not installed. Install it with npm install -g bun (or https://bun.sh/) and retry.\n' >&2
        return 1
    fi
    if [ "${1:-}" = update ]; then
        bun "$_gjcdev_updater" "$repo"
    else
        cli="$repo/packages/coding-agent/src/cli.ts"
        [ -f "$cli" ] || { printf 'GJC CLI not found at %s; run gjcdev update\n' "$cli" >&2; return 1; }
        if [ -n "${ZSH_VERSION:-}" ]; then
            # Let Ovis match the foreground process to the GJC extension's session.
            ARGV0=gjc bun "$cli" "$@"
        else
            bun "$cli" "$@"
        fi
    fi
}
