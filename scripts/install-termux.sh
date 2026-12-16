#!/data/data/com.termux/files/usr/bin/bash
# Run in paired Termux after quitting Emacs. Keep a checkout for git pull.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd -P)
app=/data/data/org.gnu.emacs/files
target="$app/.emacs.d"

if [[ ! -w "$app" || ! -x "$app" ]]; then
    echo "Open the paired Emacs app once, quit it, then rerun from paired Termux." >&2
    exit 1
fi
if [[ ! -f "$repo/init.el" || ! -f "$repo/early-init.el" || ! -f "$repo/lisp/mm-library.el" ]]; then
    echo "Run this script from a complete Mobilemacs checkout." >&2
    exit 1
fi
for init in "$app/.emacs" "$app/.emacs.el" "$app/.emacs.elc"; do
    if [[ -e "$init" ]]; then
        echo "$init takes precedence. Move it aside before installing." >&2
        exit 1
    fi
done
case "${1:-}" in
    --with-quantum-notes)
        if [[ ! -e "$HOME/quantum-notes" ]]; then
            git clone https://github.com/Mihir-Null/quantum-notes.git "$HOME/quantum-notes"
        fi ;;
    "") ;;
    *) echo "Usage: bash scripts/install-termux.sh [--with-quantum-notes]" >&2; exit 2 ;;
esac

if [[ "$target" -ef "$repo" ]]; then
    echo "Mobilemacs is already installed."
    exit 0
fi
if [[ "$repo/" == "$(realpath -m "$target")/"* ]]; then
    echo "Keep the checkout outside the existing .emacs.d directory." >&2
    exit 1
fi

backup=
if [[ -e "$target" || -L "$target" ]]; then
    backup="$target.before-mobilemacs-$(date +%Y%m%d-%H%M%S)"
    [[ ! -e "$backup" && ! -L "$backup" ]] || exit 1
    mv -T -- "$target" "$backup"
    echo "Saved previous config at $backup"
fi
if ! ln -sT -- "$repo" "$target"; then
    if [[ -n "$backup" ]]; then mv -T -- "$backup" "$target"; fi
    exit 1
fi
echo "Linked $target to $repo. Restart Emacs and tap Library."
