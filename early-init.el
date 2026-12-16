;;; early-init.el --- Mobilemacs: settings needed before the first frame -*- lexical-binding: t; -*-

;;; Commentary:

;; Emacs reads this file before it creates the first frame and before
;; package.el starts.  Only put here what must happen that early:
;; garbage-collection limits during startup, and the shape of the
;; first frame (bottom tool bar, no scroll bars).

;;; Code:

;; Raise the GC threshold while starting, then lower it again.  Phones
;; have slow storage and slower CPUs, so startup GC pauses are visible.
(setq gc-cons-threshold most-positive-fixnum)
(add-hook 'emacs-startup-hook
          (lambda () (setq gc-cons-threshold (* 16 1024 1024))))

;; Frame shape.  The tool bar goes to the bottom, near the thumbs and the
;; on-screen keyboard.  Scroll bars are useless with touch scrolling.
(setq default-frame-alist
      (append '((tool-bar-lines . 0)
                (tool-bar-position . bottom)
                (vertical-scroll-bars . nil)
                (horizontal-scroll-bars . nil))
              default-frame-alist))
(setq tool-bar-position 'bottom)

;; Termux programs (git, rg, node...) are usable only when Termux shares
;; Emacs's user ID, i.e. both come from matching signed builds.  Its bin
;; directory is then readable; otherwise this does nothing.
(defconst mm-termux-bin "/data/data/com.termux/files/usr/bin"
  "Termux's program directory, as seen from the Android port.")

(when (and (eq system-type 'android) (file-executable-p mm-termux-bin))
  (setenv "PREFIX" (directory-file-name (file-name-directory mm-termux-bin)))
  (setenv "PATH" (mapconcat #'identity
                            (cons mm-termux-bin
                                  (delete mm-termux-bin
                                          (split-string (or (getenv "PATH") "") ":" t)))
                            ":"))
  (setq exec-path (cons mm-termux-bin (delete mm-termux-bin exec-path))))

(setq inhibit-startup-screen t)

;;; early-init.el ends here
