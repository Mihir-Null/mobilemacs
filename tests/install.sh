#!/usr/bin/env bash
# Exercise the installer against a disposable app home, never a real Android app.
set -eu
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
export HOME="$temp/home"
app="$temp/app"
repo="$temp/repo"
mkdir -p "$app/.emacs.d" "$repo/scripts" "$repo/lisp" "$HOME/quantum-notes"
touch "$app/.emacs.d/existing" "$repo/init.el" "$repo/early-init.el" "$repo/lisp/mm-library.el"
sed "s|^app=/data/data/org.gnu.emacs/files$|app='$app'|" scripts/install-termux.sh > "$repo/scripts/install-termux.sh"
grep -Fqx "app='$app'" "$repo/scripts/install-termux.sh"
touch "$app/.emacs"
if bash "$repo/scripts/install-termux.sh"; then exit 1; fi
test -f "$app/.emacs.d/existing"
rm "$app/.emacs"
bash "$repo/scripts/install-termux.sh" --with-quantum-notes
test -f "$app"/.emacs.d.before-mobilemacs-*/existing
test "$app/.emacs.d" -ef "$repo"
bash "$repo/scripts/install-termux.sh"
test "$app/.emacs.d" -ef "$repo"
