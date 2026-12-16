;;; mm-modeline.el --- Full-width touch navigation and document actions -*- lexical-binding: t; -*-

;;; Code:

(require 'mm-ui)
(require 'mouse)

(declare-function mm-home "mm-home")
(declare-function mm-home-more "mm-home")
(declare-function mm-toolbar-back "mm-toolbar")
(declare-function mm-library "mm-library")
(declare-function mm-notes-panel "mm-notes")
(declare-function mm-projects "mm-projects")

(defvar-local mm-mode-line-buttons nil
  "Extra document actions (LABEL COMMAND HELP).  LABEL may be a function.")

(defun mm-mode-line-add-button (label command help)
  "Register a document LABEL for COMMAND with HELP in this buffer."
  (setq mm-mode-line-buttons
        (append (seq-remove (lambda (b) (eq command (cadr b))) mm-mode-line-buttons)
                (list (list label command help)))))

(defun mm-mode-line-menu ()
  "Show actions for the current buffer without losing the selection."
  (interactive)
  (popup-menu
   (easy-menu-create-menu
    (buffer-name)
    '(["Switch buffer" switch-to-buffer t]
      ["Find file" find-file t]
      ["Save" save-buffer buffer-file-name]
      ["Undo" undo-only (not buffer-read-only)]
      ["Context menu" context-menu-open t]
      ["Show keyboard" mm-keyboard-show t]
      ["Toggle extra keys" mm-keyboard-toggle-key-row t]
      ["Run command" execute-extended-command t]
      ["Close buffer" kill-current-buffer t]))))

(defconst mm-mode-line-tabs
  '(("Home" mm-home home) ("Library" mm-library library)
    ("Projects" mm-projects projects) ("Notes" mm-notes-panel notes)))

(defun mm-mode-line--items ()
  "Choose navigation on panels, document commands everywhere else."
  (if mm-ui-tab
      mm-mode-line-tabs
    (append '(("Back" mm-toolbar-back))
            (delq nil
                  (mapcar (lambda (button)
                            (let ((label (car button)))
                              (when (functionp label) (setq label (funcall label)))
                              (when label (list label (cadr button) nil (nth 2 button)))))
                          mm-mode-line-buttons))
            (unless mm-mode-line-buttons '(("Buffers" switch-to-buffer)))
            '(("More" mm-mode-line-menu) ("Home" mm-home)))))

(defun mm-mode-line--bar ()
  "Lay out equal touch targets, with no dependency on icon fonts."
  (let* ((items (mm-mode-line--items))
         (width (/ (- (window-pixel-width) 2) (length items))))
    (mapconcat
     (lambda (item)
       (let* ((command (nth 1 item))
              (map (make-mode-line-mouse-map 'mouse-1 command))
              (label (car item))
              (face (if (and mm-ui-tab (eq mm-ui-tab (nth 2 item)))
                        'mm-ui-primary 'mm-ui-secondary)))
         (define-key map [mode-line mouse-2] command)
         (when (> (mm-ui--width (propertize label 'face face)) (- width 3))
           (setq face (list :height 0.8 :inherit face)))
         (propertize (mm-ui--center label width face 2.65)
                     'local-map map 'mouse-face 'highlight
                     'help-echo (or (nth 3 item) label))))
     items "")))

(setq-default mode-line-format '((:eval (mm-mode-line--bar))))

(defun mm-mode-line-apply-padding (&rest _)
  "Remove the desktop bevel around the navigation bar."
  (dolist (face '(mode-line mode-line-active mode-line-inactive))
    (when (facep face)
      (set-face-attribute face nil :box nil :overline nil :underline nil))))

(mm-mode-line-apply-padding)
(add-hook 'enable-theme-functions #'mm-mode-line-apply-padding)

(provide 'mm-modeline)
;;; mm-modeline.el ends here
