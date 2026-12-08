;;; mm-core.el --- Mobilemacs: defaults and shared helpers -*- lexical-binding: t; -*-

;;; Commentary:

;; Defaults that every other module assumes, plus the few helpers they
;; share.  Nothing here installs a package.
;;
;; Data safety comes first on a phone: Android may kill Emacs at any
;; time, and notes are often synced (Syncthing, git) from a desktop.
;; Hence auto-revert, save on focus loss, and history that persists.

;;; Code:

(require 'autorevert)
(require 'recentf)
(require 'savehist)
(require 'saveplace)
(require 'bookmark)
(require 'package)

(defgroup mobilemacs nil
  "A touch-first Emacs configuration for Android."
  :group 'emacs
  :prefix "mm-")

(defun mm-android-p ()
  "Return non-nil when running on the Android port of Emacs.
A function rather than a constant, so tests can bind `system-type'."
  (eq system-type 'android))

(defun mm-var-file (name)
  "Return the absolute path of NAME inside Mobilemacs's var/ directory."
  (let ((dir (locate-user-emacs-file "var/")))
    (make-directory dir t)
    (expand-file-name name dir)))

;;; Packages

(defvar mm-install-packages (not (getenv "MOBILEMACS_NO_INSTALL"))
  "Non-nil means `mm-package' installs missing packages.
Set the environment variable MOBILEMACS_NO_INSTALL to run offline;
features whose package is missing then stay off.")

(defvar mm--archives-refreshed nil
  "Non-nil once the archive index was refreshed in this session.")

(defun mm-ensure-package (package)
  "Install PACKAGE unless present; return non-nil if it can be loaded.
Refreshes the archive index at most once per session, and only when a
package is missing, so a start that installs nothing uses no network."
  (cond
   ((or (package-installed-p package) (locate-library (symbol-name package))) t)
   ((not mm-install-packages) nil)
   (t
    (condition-case err
        (progn
          (unless mm--archives-refreshed
            (package-refresh-contents)
            (setq mm--archives-refreshed t))
          (package-install package)
          t)
      (error
       (display-warning 'mobilemacs
                        (format "Could not install %s: %s"
                                package (error-message-string err)))
       nil)))))

(defmacro mm-package (package &rest body)
  "Ensure PACKAGE is installed and loaded, then run BODY.
Return non-nil when PACKAGE is available.  Without it, BODY is skipped."
  (declare (indent 1))
  `(when (and (mm-ensure-package ',package)
              (require ',package nil t))
     ,@body
     t))

;;; Encoding and basic behaviour

(set-language-environment "UTF-8")
(setq-default indent-tabs-mode nil
              fill-column 80)
(setq use-short-answers t
      ring-bell-function #'ignore      ; long-press beeps otherwise
      visible-bell nil
      confirm-kill-processes nil
      sentence-end-double-space nil
      require-final-newline t
      kill-do-not-save-duplicates t
      save-interprogram-paste-before-kill t)

(delete-selection-mode 1)

;; The menu bar costs a row of screen; its menus stay reachable from the
;; mode line and the home screen.
(menu-bar-mode -1)
(advice-add 'display-startup-echo-area-message :override #'ignore)

;;; Files: backups, auto-save, revert, history

(setq backup-directory-alist `(("." . ,(mm-var-file "backup/")))
      backup-by-copying t
      version-control t
      delete-old-versions t
      auto-save-list-file-prefix (mm-var-file "auto-save/sessions-")
      auto-save-file-name-transforms `((".*" ,(mm-var-file "auto-save/") t))
      create-lockfiles nil)
(make-directory (mm-var-file "auto-save/") t)

;; Synced notes change under us: follow the disk.
(setq auto-revert-avoid-polling t
      auto-revert-check-vc-info nil
      global-auto-revert-non-file-buffers t)
(global-auto-revert-mode 1)

(setq recentf-save-file (mm-var-file "recentf")
      recentf-max-saved-items 200
      recentf-auto-cleanup 'never)   ; cleanup stats every file: slow on FUSE
(let ((inhibit-message t)) (recentf-mode 1))

(setq savehist-file (mm-var-file "savehist"))
(savehist-mode 1)

(setq save-place-file (mm-var-file "places"))
(save-place-mode 1)

(setq bookmark-default-file (mm-var-file "bookmarks")
      bookmark-save-flag 1)

(defun mm-save-all-buffers ()
  "Save every modified file buffer without asking."
  (interactive)
  (save-some-buffers t))

;; Android may stop Emacs whenever it leaves the screen.
(add-function :after after-focus-change-function
              (lambda ()
                (unless (frame-focus-state)
                  (save-some-buffers t))))

;;; Display

(setq-default truncate-lines nil
              word-wrap t)
(setq column-number-mode t
      use-dialog-box nil
      echo-keystrokes 0.02
      resize-mini-windows t
      enable-recursive-minibuffers t)

(add-hook 'text-mode-hook #'visual-line-mode)
(defun mm-core--wrap-prefix ()
  "Indent wrapped lines like their first line, except in `org-indent-mode'."
  (when (and (fboundp 'visual-wrap-prefix-mode)   ; Emacs 30
             (not (bound-and-true-p org-indent-mode)))
    (visual-wrap-prefix-mode (if visual-line-mode 1 -1))))
(add-hook 'visual-line-mode-hook #'mm-core--wrap-prefix)

;; Theme: the desktop configuration uses Modus Operandi too.
(defcustom mm-theme 'modus-operandi
  "Theme to load at startup, or nil to keep the default faces."
  :type '(choice symbol (const nil)))

(when mm-theme
  (load-theme mm-theme t))

(defcustom mm-font-height 140
  "Default face height in 1/10 pt.  Larger means bigger tap targets."
  :type 'integer)

(set-face-attribute 'default nil :height mm-font-height)

(provide 'mm-core)
;;; mm-core.el ends here
