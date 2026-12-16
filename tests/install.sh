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

# Bad downloads must not replace a working font. Never contact GitHub here.
export PREFIX="$temp/usr"
mkdir -p "$PREFIX/share/fonts/TTF" "$PREFIX/bin" "$app/fonts"
touch "$PREFIX/share/fonts/TTF/DejaVuSerif.ttf"
font="$app/fonts/JetBrainsMonoNerdFontMono-Regular.ttf"
echo existing > "$font"
sed "s|^app=/data/data/org.gnu.emacs/files$|app='$app'|" scripts/install-fonts-termux.sh > "$temp/fonts.sh"
grep -Fqx "app='$app'" "$temp/fonts.sh"
cat > "$PREFIX/bin/curl" <<'STUB'
#!/usr/bin/env bash
while [[ $# -gt 0 && $1 != -o ]]; do shift; done
printf 'invalid font' > "$2"
STUB
chmod +x "$PREFIX/bin/curl"
if LC_ALL=C PATH="$PREFIX/bin:$PATH" bash "$temp/fonts.sh" >"$temp/log" 2>&1; then exit 1; fi
grep -q 'JetBrainsMonoNerdFontMono-Regular.ttf: FAILED' "$temp/log"
grep -qx existing "$font"
