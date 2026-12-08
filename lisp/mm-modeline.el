;;; mm-modeline.el --- Mobilemacs: a tappable mode line -*- lexical-binding: t; -*-

;;; Commentary:

;; A short mode line for a narrow screen, where each part is a button:
;;
;;   ● notes.org  Org   ............   [Edit] [⋮] [✕]
;;
;;   ●/○/◌      modified, saved or read-only; tap to save
;;   name       tap to switch buffer
;;   mode       tap for the major mode's menu
;;   [Edit]...  buffer-local buttons that modules add
;;   ⋮          context menu at point
;;   ✕          close the buffer
;;
;; The mode line is drawn taller than usual (a box in its own background
;; colour), so the buttons are large enough to hit with a thumb.

;;; Code:

(require 'mm-core)
(require 'mouse)

(defface mm-mode-line-button
  '((t :inherit mode-line-emphasis :weight bold))
  "Face of buttons in the mode line."
  :group 'mobilemacs)

(defcustom mm-mode-line-padding 6
  "Extra pixels above and below the mode line text, for tapping."
  :type 'integer
  :group 'mobilemacs)

(defvar-local mm-mode-line-buttons nil
  "Buffer-local mode line buttons: list of (LABEL COMMAND HELP).
LABEL may also be a function returning the label, or nil to hide it.")

(defun mm-mode-line-add-button (label command help)
  "Add a mode line button LABEL running COMMAND with HELP, in this buffer."
  (setq mm-mode-line-buttons
        (append (seq-remove (lambda (b) (eq (nth 1 b) command))
                            mm-mode-line-buttons)
                (list (list label command help)))))

(defun mm-mode-line-button (label command help)
  "Return mode line text LABEL that runs COMMAND when tapped.
HELP is shown as a tooltip."
  (propertize (concat " " label " ")
              'face 'mm-mode-line-button
              'mouse-face 'mode-line-highlight
              'help-echo help
              'local-map (make-mode-line-mouse-map 'mouse-1 command)))

;;; Commands behind the buttons

(defun mm-mode-line-save-or-show ()
  "Save the buffer if modified."
  (interactive)
  (if (and buffer-file-name (buffer-modified-p))
      (save-buffer)
    (message "%s" (or buffer-file-name (buffer-name)))))

(defun mm-mode-line-mode-menu (event)
  "Show the major mode's menu at the mode line position of EVENT."
  (interactive "e")
  (popup-menu (mouse-menu-major-mode-map) event))

(defun mm-mode-line-context-menu ()
  "Open the context menu at point."
  (interactive)
  (context-menu-open))

(defun mm-mode-line-close ()
  "Kill the current buffer, asking first if it has unsaved changes."
  (interactive)
  (kill-current-buffer))

;;; Segments

(defun mm-mode-line--state ()
  "Segment: modified state."
  (let ((modified (and (buffer-file-name) (buffer-modified-p))))
    (propertize (cond (buffer-read-only " ◌ ") (modified " ● ") (t " ○ "))
                'help-echo (cond (buffer-read-only "Read-only")
                                 (modified "Modified: tap to save")
                                 (t "Saved"))
                'mouse-face 'mode-line-highlight
                'local-map (make-mode-line-mouse-map
                            'mouse-1 #'mm-mode-line-save-or-show))))

(defun mm-mode-line--name-width ()
  "Columns left for the buffer name once the other segments are drawn."
  (max 6 (- (window-total-width)
            3                                   ; state
            (string-width (mm-mode-line--mode))
            (string-width (mm-mode-line--buttons))
            2)))

(defun mm-mode-line--name ()
  "Segment: buffer name."
  (propertize (concat (truncate-string-to-width
                       (buffer-name) (mm-mode-line--name-width) nil nil "…")
                      " ")
              'face 'mode-line-buffer-id
              'help-echo "Tap to switch buffer"
              'mouse-face 'mode-line-highlight
              'local-map (make-mode-line-mouse-map 'mouse-1 #'switch-to-buffer)))

(defun mm-mode-line--mode ()
  "Segment: major mode name."
  (propertize (concat " " (format-mode-line mode-name) " ")
              'help-echo "Tap for this mode's menu"
              'mouse-face 'mode-line-highlight
              'local-map (make-mode-line-mouse-map
                          'mouse-1 #'mm-mode-line-mode-menu)))

(defun mm-mode-line--buttons ()
  "Segment: buffer-local buttons, then the global ⋮ and ✕."
  (concat
   (mapconcat (lambda (b)
                (let ((label (if (functionp (car b)) (funcall (car b)) (car b))))
                  (if label (mm-mode-line-button label (nth 1 b) (nth 2 b)) "")))
              mm-mode-line-buttons "")
   (mm-mode-line-button "⋮" #'mm-mode-line-context-menu "Menu for the text at point")
   (mm-mode-line-button "✕" #'mm-mode-line-close "Close this buffer")))

(setq-default
 mode-line-format
 '((:eval (mm-mode-line--state))
   (:eval (mm-mode-line--name))
   (:eval (mm-mode-line--mode))
   mode-line-format-right-align
   (:eval (mm-mode-line--buttons))))

(defun mm-mode-line-apply-padding (&rest _)
  "Give the mode line faces a box of their own colour, to make them taller."
  (dolist (face '(mode-line mode-line-active mode-line-inactive))
    (when (facep face)
      (let ((bg (face-background face nil t)))
        (set-face-attribute face nil
                            :box (list :line-width (cons 1 mm-mode-line-padding)
                                       :color bg :style nil))))))

(mm-mode-line-apply-padding)
(add-hook 'enable-theme-functions #'mm-mode-line-apply-padding)

(provide 'mm-modeline)
;;; mm-modeline.el ends here
