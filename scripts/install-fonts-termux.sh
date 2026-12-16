#!/data/data/com.termux/files/usr/bin/bash
# Run in the Termux app paired with Emacs. Only install fonts for Emacs.
set -euo pipefail
app=/data/data/org.gnu.emacs/files
dest="$app/fonts"
dejavu="${PREFIX:?Run in Termux}/share/fonts/TTF"
base=https://raw.githubusercontent.com/ryanoasis/nerd-fonts/v3.5.1/patched-fonts/JetBrainsMono/Ligatures

if [[ ! -w "$app" || ! -x "$app" ]]; then
    echo "Open paired Emacs once, quit it, and run this in the matching Termux app." >&2
    exit 1
fi
if ! command -v curl >/dev/null || [[ ! -r "$dejavu/DejaVuSerif.ttf" ]]; then
    echo "Run pkg install curl ttf-dejavu in Termux first." >&2
    exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for style in Regular Bold Italic BoldItalic; do
    file="JetBrainsMonoNerdFontMono-$style.ttf"
    curl -fsSL --retry 2 "$base/$file" -o "$tmp/$file"
done

# Verify the exact four static, fixed-width Nerd Fonts before touching the app.
(cd "$tmp" && sha256sum -c - <<'SUMS'
f2a5ea6cfab397445ffab00c0370927b66d61e560a05db5db271b42006381c1a  JetBrainsMonoNerdFontMono-Regular.ttf
bfcf9a917276ffc058867d87cbc8a5b2f1ab0f4b710e9170dc02763ccb80bd4b  JetBrainsMonoNerdFontMono-Bold.ttf
31efd6ead98746f5b0afa1ee6dba60267ad48db36428360bee327bec10621f97  JetBrainsMonoNerdFontMono-Italic.ttf
9dba502e00e35209f6ed2a151c7376c051657b067cdebbc6e52d06cb9002cf31  JetBrainsMonoNerdFontMono-BoldItalic.ttf
SUMS
)
cp "$dejavu"/DejaVuSerif{,-Bold,-Italic,-BoldItalic}.ttf "$tmp/"
cp "$dejavu"/DejaVuSans{,-Bold,-Oblique,-BoldOblique}.ttf "$tmp/"
mkdir -p "$dest"
cp "$tmp"/*.ttf "$dest/"
echo "Installed fonts in $dest. Restart Emacs and check Home > More > Fonts."
