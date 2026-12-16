#!/bin/sh
# Render Mobilemacs on a phone-sized virtual screen and save screenshots
# of each scene in tests/shots.el to screenshots/tmp/.
#
# Usage: tests/screenshot.sh [EMACS] [WIDTHxHEIGHT]
# Needs Xvfb (xvfb-run) and ImageMagick (import).  Use an Emacs built
# with Lucid or no toolkit: its tool bar is drawn by Emacs itself, like
# on Android.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
emacs=${1:-emacs}
size=${2:-720x1440}
home="$root/.test-home/shot-init"
mkdir -p "$home" "$root/screenshots/tmp"
cat > "$home/early-init.el" <<EOI
(load "$root/early-init.el" nil t)
EOI
cat > "$home/init.el" <<EOI
(setq mm-keyboard-key-row nil
      mm-notes-directory "$root/tests/fixtures/notes/"
      user-emacs-directory "$root/.test-home/")
(setq package-user-dir (expand-file-name "elpa/" user-emacs-directory))
(when-let* ((site (getenv "MM_TEST_SITE_LISP")))
  (dolist (dir (directory-files site t "\\\\\`[^.]"))
    (dolist (sub '("" "lisp" "extensions"))
      (let ((path (expand-file-name sub dir)))
        (when (file-directory-p path) (add-to-list 'load-path path))))))
(package-initialize)
(load "$root/init.el" nil t)
(add-hook 'emacs-startup-hook
          (lambda () (run-at-time 2 nil #'load "$root/tests/shots.el" nil t)))
EOI
cd "$root"
MM_SHOT_DIR="$root/screenshots/tmp" MM_ROOT="$root" \
  xvfb-run -a -s "-screen 0 ${size}x24 -dpi 160" \
  "$emacs" --init-directory="$home"
