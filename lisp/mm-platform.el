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
(defvar explicit-shell-file-name)
(declare-function ansi-term "term")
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

(defun mm-termux-home ()
  "Termux home when paired, without changing the Emacs home directory."
  (when (and (mm-android-p) (mm-termux-p))
    "/data/data/com.termux/files/home/"))

(defun mm-termux--shells ()
  "Use Bash for scripts, and Zsh for interactive use when installed."
  (let ((bash (expand-file-name "bash" mm-termux-bin))
        (zsh (expand-file-name "zsh" mm-termux-bin)))
    (when (file-executable-p bash)
      (setq shell-file-name bash))
    (setq explicit-shell-file-name
          (if (file-executable-p zsh) zsh shell-file-name))))

(defun mm-termux-shell ()
  "Start a terminal with Termux's HOME so Zsh can load its own rc files."
  (interactive)
  (let ((default-directory (or (mm-termux-home) (user-error "Pair Termux first")))
        (process-environment (copy-sequence process-environment)))
    (setenv "HOME" (directory-file-name default-directory))
    (setenv "SHELL" explicit-shell-file-name)
    (ansi-term explicit-shell-file-name "Termux")))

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

  (when (mm-termux-p) (mm-termux--shells))

  ;; Other apps' "Open with Emacs" and org-protocol go through the server.
  (require 'server)
  (with-demoted-errors "Emacs server: %S"
    (unless (server-running-p) (server-start)))

  (when-let* ((home (mm-termux-home)) ((file-accessible-directory-p home)))
    (setq default-directory home)))

(provide 'mm-platform)
;;; mm-platform.el ends here
