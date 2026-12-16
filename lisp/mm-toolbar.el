;;; mm-toolbar.el --- Mobilemacs: the bottom tool bar -*- lexical-binding: t; -*-

;;; Commentary:

;; One row of global buttons at the bottom of the frame, within thumb
;; reach.  The same row shows in every buffer, so muscle memory works:
;; modes that set their own `tool-bar-map' do not replace it.
;;
;; Other modules add buttons with `mm-toolbar-add'; buttons are ordered
;; by their position number.

;;; Code:

(require 'mm-core)
(require 'mm-icons)
(require 'tool-bar)

(defvar tool-bar-always-show-default)

(defvar mm-toolbar-buttons nil
  "Tool bar buttons: list of (POSITION KEY LABEL ICON COMMAND HELP).")

(defun mm-toolbar-add (position key label icon command help)
  "Add a tool bar button, replacing any button with the same KEY.
POSITION orders the buttons (smaller is further left).  LABEL is the
badge text, ICON the etc/images fallback, COMMAND what a tap runs and
HELP its tooltip."
  (setq mm-toolbar-buttons
        (sort (cons (list position key label icon command help)
                    (seq-remove (lambda (b) (eq (nth 1 b) key))
                                mm-toolbar-buttons))
              (lambda (a b) (< (car a) (car b)))))
  (mm-toolbar-rebuild))

(defun mm-toolbar-remove (key)
  "Remove the tool bar button KEY."
  (setq mm-toolbar-buttons
        (seq-remove (lambda (b) (eq (nth 1 b) key)) mm-toolbar-buttons))
  (mm-toolbar-rebuild))

(defun mm-toolbar-rebuild ()
  "Rebuild the global `tool-bar-map' from `mm-toolbar-buttons'."
  (let ((map (make-sparse-keymap)))
    (dolist (button (reverse mm-toolbar-buttons))
      (pcase-let ((`(,_ ,key ,label ,icon ,command ,help) button))
        (define-key map (vector key)
                    `(menu-item ,label ,command
                                :help ,help
                                :image ,(mm-icon label icon)))))
    (setq-default tool-bar-map map)
    (force-mode-line-update t)))

(defun mm-toolbar-back ()
  "Back out of whatever is going on, like a phone's back button.
In order: leave the minibuffer, drop the selection, close a popped-up
window, or go to the previous buffer."
  (interactive)
  (cond
   ((or (minibufferp) (> (minibuffer-depth) 0)) (abort-recursive-edit))
   ((region-active-p) (deactivate-mark))
   ((and (window-parameter nil 'quit-restore)
         (not (one-window-p)))
    (quit-window))
   ((not (one-window-p)) (delete-window))
   (t (previous-buffer))))

;; The default row.  Home, sidebar and search come from other modules
;; when they load; these work with plain Emacs.
(mm-toolbar-add 10 'mm-back  "Back" "left-arrow" #'mm-toolbar-back "Close this view, or go back")
(mm-toolbar-add 40 'mm-open "Open" "open" #'find-file "Open a file")
(mm-toolbar-add 60 'mm-undo "Undo" "undo" #'undo-only "Undo")
(mm-toolbar-add 70 'mm-save "Save" "save" #'save-buffer "Save this file")
(mm-toolbar-add 90 'mm-mx "M-x" "jump-to" #'execute-extended-command "Run any command (M-x)")

;; Badges are drawn in the theme's colours: redraw after a theme change.
(add-hook 'enable-theme-functions (lambda (&rest _) (mm-toolbar-rebuild)) 90)

(setq tool-bar-always-show-default t)
(tool-bar-mode (if (bound-and-true-p mm-keyboard-key-row) 1 -1))

(provide 'mm-toolbar)
;;; mm-toolbar.el ends here
