;;; mm-platform.el --- Mobilemacs: Android, Termux and storage -*- lexical-binding: t; -*-

;;; Commentary:

;; Everything that differs between the Android port and a desktop Emacs.
;; On a desktop this module only defines helpers, so the configuration
;; can be developed and tested there.
;;
;; Termux: early-init.el puts Termux's bin directory on PATH when Termux
;; is paired with Emacs (same signing key and sharedUserId).  Features
;; that need a program ask `mm-program-p' and switch themselves off
;; when it is missing.

;;; Code:

(require 'mm-core)

(defvar mm-termux-bin)                  ; early-init.el
(defvar android-pass-multimedia-buttons-to-system)
(defvar ls-lisp-use-insert-directory-program)
(defvar ls-lisp-dirs-first)
(defvar ls-lisp-verbosity)
(declare-function server-running-p "server")
(declare-function android-request-storage-access "androidfns.c")

(defcustom mm-storage-root
  (if (mm-android-p) "/storage/emulated/0/" (expand-file-name "~/"))
  "Root of the shared storage where synced notes and repositories live."
  :type 'directory
  :group 'mobilemacs)

(defun mm-termux-p ()
  "Return non-nil when Termux programs are runnable from Emacs."
  (and (boundp 'mm-termux-bin)
       (member mm-termux-bin exec-path)
       t))

(defun mm-program-p (program)
  "Return non-nil when PROGRAM is on `exec-path'."
  (and (executable-find program) t))

;;; Android specifics

(defun mm-request-storage-access ()
  "Ask Android for access to shared storage (needed once per install)."
  (interactive)
  (cond
   ((fboundp 'android-request-storage-access)
    (android-request-storage-access))
   (t (message "Storage access is only requested on Android"))))

(when (mm-android-p)
  ;; Listing directories with Emacs's own `ls' emulation starts no
  ;; subprocess, which is much faster through Android's executable loader.
  (require 'ls-lisp)
  (setq ls-lisp-use-insert-directory-program nil
        ls-lisp-dirs-first t
        ls-lisp-verbosity nil)

  ;; Volume keys reach Emacs: use them to turn pages.  Pressing
  ;; volume-down several times quickly still quits, like C-g.
  (setq android-pass-multimedia-buttons-to-system nil)
  (keymap-global-set "<volume-up>" #'scroll-down-command)
  (keymap-global-set "<volume-down>" #'scroll-up-command)

  ;; Termux's bash for M-x shell and shell-command, when paired.
  (when (mm-termux-p)
    (setq shell-file-name (expand-file-name "bash" mm-termux-bin)))

  ;; Other apps' "Open with Emacs" and org-protocol go through the server.
  (require 'server)
  (unless (server-running-p) (server-start))

  (setq default-directory mm-storage-root))

(provide 'mm-platform)
;;; mm-platform.el ends here
