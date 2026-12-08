;;; mm-review.el --- Mobilemacs: Git status, diffs and small commits -*- lexical-binding: t; -*-

;;; Commentary:

;; Reviewing on a phone means: see what changed, read the diff, maybe fix
;; a line, commit, push.  With Termux's git paired, Magit does this, with
;; two touch changes:
;;
;; - tapping a section heading (a file, a hunk) folds or unfolds it;
;; - the mode line gets [Menu] (Magit's dispatch menu, which is tappable)
;;   and [Refresh].
;;
;; Without git, the Review buttons fall back to the built-in VC commands,
;; which can still show diffs of files edited in Emacs if git is reached
;; over TRAMP.

;;; Code:

(require 'mm-core)
(require 'mm-platform)
(require 'mm-modeline)
(require 'eieio)

(declare-function magit-status "magit-status")
(declare-function magit-dispatch "magit")
(declare-function magit-refresh "magit-mode")
(declare-function magit-section-toggle "magit-section")
(declare-function magit-current-section "magit-section")
(declare-function magit-section-content-p "magit-section")
(declare-function magit-pull "magit-pull")
(declare-function magit-push "magit-push")
(declare-function magit-log-current "magit-log")
(declare-function magit-diff-unstaged "magit-diff")
(declare-function magit-display-buffer-fullframe-status-v1 "magit-mode")
(declare-function mm-home-add "mm-home")
(defvar magit-section-mode-map)
(defvar magit-display-buffer-function)
(defvar touch-screen-set-point-commands)

(defun mm-review-git-p ()
  "Return non-nil when git can run."
  (mm-program-p "git"))

(defun mm-review-magit-p ()
  "Return non-nil when Magit is usable, installing it on first call."
  (and (mm-review-git-p)
       (mm-package magit)))

;;; Touch in Magit

(defun mm-review-tap (event)
  "Fold or unfold the Magit section tapped in EVENT; else set point."
  (interactive "e")
  (mouse-set-point event)
  (when-let* ((section (magit-current-section)))
    (when (and (magit-section-content-p section)
               (= (line-beginning-position)
                  (save-excursion (goto-char (with-no-warnings (slot-value section 'start)))
                                  (line-beginning-position))))
      (magit-section-toggle section))))

(defun mm-review--magit-setup ()
  "Touch bindings and buttons for Magit."
  (keymap-set magit-section-mode-map "<mouse-1>" #'mm-review-tap)
  (setq magit-display-buffer-function
        #'magit-display-buffer-fullframe-status-v1))

(with-eval-after-load 'magit-section
  (mm-review--magit-setup))

(with-eval-after-load 'touch-screen
  (add-to-list 'touch-screen-set-point-commands #'mm-review-tap))

(defun mm-review--magit-buttons ()
  "Add Menu and Refresh buttons to Magit buffers."
  (mm-mode-line-add-button "Menu" #'magit-dispatch "Magit's command menu")
  (mm-mode-line-add-button "↻" #'magit-refresh "Refresh"))

(add-hook 'magit-mode-hook #'mm-review--magit-buttons)

;;; Commands for the home screen

(defun mm-review-status ()
  "Show the Git status of the current project."
  (interactive)
  (if (mm-review-magit-p)
      (call-interactively #'magit-status)
    (call-interactively #'vc-dir)))

(defun mm-review-diff ()
  "Show uncommitted changes."
  (interactive)
  (if (mm-review-magit-p)
      (magit-diff-unstaged)
    (call-interactively #'vc-root-diff)))

(defun mm-review-log ()
  "Show the history of the current branch."
  (interactive)
  (if (mm-review-magit-p)
      (magit-log-current nil)
    (call-interactively #'vc-print-root-log)))

(defun mm-review-pull ()
  "Pull from the remote."
  (interactive)
  (if (mm-review-magit-p)
      (call-interactively #'magit-pull)
    (call-interactively #'vc-pull)))

(defun mm-review-push ()
  "Push to the remote."
  (interactive)
  (if (mm-review-magit-p)
      (call-interactively #'magit-push)
    (call-interactively #'vc-push)))

(with-eval-after-load 'mm-home
  (mm-home-add "Review" "Git status" #'mm-review-status)
  (mm-home-add "Review" "Changes" #'mm-review-diff)
  (mm-home-add "Review" "History" #'mm-review-log)
  (mm-home-add "Review" "Pull" #'mm-review-pull #'mm-review-git-p)
  (mm-home-add "Review" "Push" #'mm-review-push #'mm-review-git-p))

(provide 'mm-review)
;;; mm-review.el ends here
