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
      (append '((tool-bar-position . bottom)
                (vertical-scroll-bars . nil)
                (horizontal-scroll-bars . nil))
              default-frame-alist))
(setq tool-bar-position 'bottom)

(setq inhibit-startup-screen t
      frame-inhibit-implied-resize t)

;;; early-init.el ends here
