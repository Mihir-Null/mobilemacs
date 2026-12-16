;;; mm-ui.el --- Native text controls for phone-sized windows -*- lexical-binding: t; -*-

;;; Code:

(require 'mm-core)
(require 'button)
(require 'face-remap)
(require 'subr-x)
(declare-function mm-termux-home "mm-platform")

(defvar-local mm-ui-tab nil "Selected navigation destination on a panel.")
(defvar-local mm-ui--grids nil)
(defvar-local mm-ui--size nil)

(defun mm-ui-path (path)
  "Distinguish the paired Termux home in a compact label for PATH."
  (let ((home (and (fboundp 'mm-termux-home) (mm-termux-home))))
    (if (and home (string-prefix-p home path))
        (concat "Termux  ~/" (substring path (length home)))
      (abbreviate-file-name path))))

(defface mm-ui-surface
  '((((background dark)) :inherit variable-pitch :background "#10141b" :foreground "#e3e8f1")
    (t :inherit variable-pitch :background "#f7f9ff" :foreground "#191c23"))
  "Panel background." :group 'mobilemacs)

(defface mm-ui-title
  '((t :inherit variable-pitch :weight bold :height 1.65))
  "Page title." :group 'mobilemacs)

(defface mm-ui-muted
  '((((background dark)) :foreground "#bec7d8" :inherit variable-pitch :height 0.92)
    (t :foreground "#49576d" :inherit variable-pitch :height 0.92))
  "Secondary information." :group 'mobilemacs)

(defface mm-ui-accent
  '((((background dark)) :foreground "#adcaff" :inherit variable-pitch :weight bold)
    (t :foreground "#234f96" :inherit variable-pitch :weight bold))
  "Section heading." :group 'mobilemacs)

(defface mm-ui-primary
  '((((background dark)) :inherit variable-pitch :background "#aac7ff" :foreground "#062e62" :weight bold)
    (t :inherit variable-pitch :background "#2659a6" :foreground "#ffffff" :weight bold))
  "Primary control." :group 'mobilemacs)

(defface mm-ui-secondary
  '((((background dark)) :inherit variable-pitch :background "#293c56" :foreground "#dae7ff")
    (t :inherit variable-pitch :background "#dae7ff" :foreground "#153561"))
  "Secondary control." :group 'mobilemacs)

(defface mm-ui-card
  '((((background dark)) :background "#1e2631" :foreground "#e4ebf6" :extend t)
    (t :background "#e9eff9" :foreground "#191c23" :extend t))
  "List surface." :group 'mobilemacs)

(defun mm-ui--space (width &optional height ascent)
  "Return a stretch of WIDTH pixels with optional HEIGHT and ASCENT."
  (propertize " " 'display
              (append (list 'space :width (list (max 1 width)))
                      (when height (list :height height :ascent (or ascent 65))))))

(defun mm-ui--gap (&optional height)
  "Insert a gap of HEIGHT text lines."
  (insert (propertize "\n" 'line-height (or height 0.45))))

(defun mm-ui--width (str)
  "Measure STR in pixels including its face."
  (if (display-graphic-p) (string-pixel-width str)
    (* (string-width str) (frame-char-width))))

(defun mm-ui--center (label width face &optional height)
  "Center LABEL on a WIDTH pixel target with FACE and optional HEIGHT."
  (let* ((text (propertize label 'face face))
         (padding (max 2 (- width (mm-ui--width text))))
         (half (/ padding 2)))
    (propertize (concat (mm-ui--space half (or height 2.35) 64)
                        text (mm-ui--space (- padding half)))
                'face face)))

(defun mm-ui--call (action)
  "Invoke command or nullary function ACTION."
  (if (commandp action) (call-interactively action) (funcall action)))

(defun mm-ui--control (text action &optional help)
  "Insert tappable TEXT with ACTION and HELP, preserving its faces."
  (let ((start (point)))
    (insert text)
    (make-text-button start (point)
                      'face nil 'mouse-face 'highlight 'follow-link t
                      'help-echo help 'action (lambda (_) (mm-ui--call action)))
    ;; Keep individual label and padding faces over the button category.
    (let ((pos 0))
      (while (< pos (length text))
        (let ((end (next-single-property-change pos 'face text (length text))))
          (put-text-property (+ start pos) (+ start end) 'face
                             (or (get-text-property pos 'face text) 'default))
          (setq pos end))))))

(defun mm-ui-heading (title &optional subtitle)
  "Apply the panel layout and insert TITLE and optional SUBTITLE."
  (setq-local cursor-type nil line-spacing nil truncate-lines nil
              word-wrap t mm-ui--grids nil
              mm-ui--size (cons (window-body-width nil t) (frame-char-width)))
  (add-hook 'window-size-change-functions #'mm-ui--resize nil t)
  (face-remap-set-base 'default 'mm-ui-surface 'default)
  (mm-ui--gap 0.8)
  (insert "  " (propertize title 'face 'mm-ui-title) "\n")
  (when (and subtitle (not (string-empty-p subtitle)))
    (insert "  " (propertize subtitle 'face 'mm-ui-muted) "\n"))
  (mm-ui--gap 0.85))

(defun mm-ui-section (title)
  "Start a section with TITLE."
  (mm-ui--gap 0.55)
  (insert "  " (propertize title 'face 'mm-ui-accent) "\n")
  (mm-ui--gap))

(defun mm-ui-actions (items)
  "Insert a grid of (LABEL ACTION [HELP]) ITEMS using at most two columns."
  (when items
    (let ((start (point-marker)))
      (mm-ui--draw-actions items)
      (set-marker-insertion-type start t)
      (push (list start (point-marker) items) mm-ui--grids))))

(defun mm-ui--resize (window)
  "Reflow the action grids when WINDOW rotates or changes width."
  (with-selected-window window
    (let ((size (cons (window-body-width nil t) (frame-char-width)))
          (inhibit-read-only t))
      (unless (equal mm-ui--size size)
        (setq mm-ui--size size)
        (save-excursion
          (dolist (grid mm-ui--grids)
            (pcase-let ((`(,start ,end ,items) grid))
              (goto-char start)
              (delete-region start end)
              (let ((pos (point)))
                (mm-ui--draw-actions items)
                (set-marker start pos))
              (set-marker end (point)))))))))

(defun mm-ui--draw-actions (items)
  "Draw ITEMS at the current window width."
  (when items
    (let* ((gap (frame-char-width))
           (width (- (window-body-width nil t) (* 3 gap)))
           (longest (apply #'max (mapcar (lambda (item)
                                          (mm-ui--width (propertize (car item) 'face 'bold)))
                                        items)))
           (cols (if (> (+ longest gap) (/ width 2)) 1 2))
           (primary t))
      (while items
        (let* ((row (min cols (length items)))
               (size (/ (- width (* (1- row) gap)) row)))
          (dotimes (_ row)
            (pcase-let ((`(,label ,action . ,help) (pop items)))
              (insert (mm-ui--space gap))
              (mm-ui--control
               (mm-ui--center label size (if primary 'mm-ui-primary 'mm-ui-secondary))
               action (car help))
              (setq primary nil)))
          (insert "\n")
          (mm-ui--gap))))))

(defun mm-ui-row (title subtitle action)
  "Insert a single tappable row with TITLE and SUBTITLE invoking ACTION."
  (let* ((width (max 8 (- (window-body-width) 5)))
         (title (truncate-string-to-width (or title "") width nil nil "..."))
         (detail (and subtitle (truncate-string-to-width subtitle width nil nil "...")))
         (pad (frame-char-width))
         (fill (propertize " " 'face 'mm-ui-card 'display '(space :align-to (- right (2))))))
    (mm-ui--control
     (concat (propertize (mm-ui--space pad (if detail 1.55 2.5) (if detail 78 64))
                         'face 'mm-ui-card)
             (propertize title 'face '(variable-pitch bold mm-ui-card)) fill
             (when detail
               (concat (propertize "\n" 'face 'mm-ui-card)
                       (propertize (mm-ui--space pad 1.45 54) 'face 'mm-ui-card)
                       (propertize detail 'face '(mm-ui-muted mm-ui-card)) fill)))
     action subtitle)
    (insert (propertize "\n" 'face 'mm-ui-card))
    (mm-ui--gap 0.28)))

(provide 'mm-ui)
;;; mm-ui.el ends here
