;;; mm-home.el --- Mobilemacs: the home screen -*- lexical-binding: t; -*-

;;; Commentary:

;; A start screen of large buttons, the touch equivalent of remembering
;; key bindings.  It shows:
;;
;; - action buttons, grouped ("Start", "Notes", "Review", "View", ...);
;;   other modules add theirs with `mm-home-add';
;; - recently opened files and known projects, one tap to open.
;;
;; The grid reflows to the window width, so it works in portrait and in
;; landscape.  The tool bar's "Home" button brings it back.

;;; Code:

(require 'mm-core)
(require 'mm-toolbar)
(require 'recentf)
(require 'project)

(defface mm-home-button
  '((((background light))
     :background "#eef1f7" :foreground "#1c2a4a" :weight semibold
     :box (:line-width (3 . 10) :color "#eef1f7"))
    (((background dark))
     :background "#263048" :foreground "#e6ebf5" :weight semibold
     :box (:line-width (3 . 10) :color "#263048")))
  "Face of home screen buttons."
  :group 'mobilemacs)

(defface mm-home-heading
  '((t :inherit (variable-pitch bold) :height 1.15))
  "Face of home screen section headings."
  :group 'mobilemacs)

(defface mm-home-title
  '((t :inherit (variable-pitch bold) :height 1.5))
  "Face of the home screen title."
  :group 'mobilemacs)

(defcustom mm-home-button-width 11
  "Width of a home screen button, in characters."
  :type 'integer
  :group 'mobilemacs)

(defcustom mm-home-recent-count 8
  "Number of recent files listed on the home screen."
  :type 'integer
  :group 'mobilemacs)

(defvar mm-home-groups '("Read" "Notes" "Start" "Review" "View" "Help")
  "Order of the action groups on the home screen.")

(defvar mm-home-actions nil
  "Home screen actions: list of (GROUP LABEL COMMAND PREDICATE).")

(defun mm-home-add (group label command &optional predicate)
  "Add an action LABEL running COMMAND to the home screen GROUP.
PREDICATE, if non-nil, is called with no arguments when the screen is
drawn; the button is hidden when it returns nil."
  (setq mm-home-actions
        (append (seq-remove (lambda (a) (and (equal (nth 0 a) group)
                                             (equal (nth 1 a) label)))
                            mm-home-actions)
                (list (list group label command predicate)))))

(declare-function mm-library-open "mm-library")
(declare-function mm-notes-file-p "mm-notes")

(defun mm-home--resume ()
  "Show up to three recently read notes without listing stale paths."
  (when (and (fboundp 'mm-library-open) (fboundp 'mm-notes-file-p))
    (let (entries)
      (catch 'enough
        (dolist (file recentf-list)
          (when (and (not (file-remote-p file)) (mm-notes-file-p file)
                     (file-exists-p file))
            (let ((path file))
              (push (list (mm-home--file-label path)
                          (lambda () (mm-library-open path)) path) entries))
            (when (= 3 (length entries)) (throw 'enough t)))))
      (mm-home--insert-list "Continue reading" (nreverse entries)))))

;;; Drawing

(defun mm-home--columns ()
  "Number of buttons that fit on one row of the home window."
  (max 1 (/ (- (window-body-width) 2) (+ mm-home-button-width 2))))

(defun mm-home--button (label action &optional help)
  "Insert a button LABEL calling ACTION (a function of no arguments)."
  (insert-text-button
   (let ((pad (max 0 (- mm-home-button-width (string-width label)))))
     (concat (make-string (/ pad 2) ?\s) label
             (make-string (- pad (/ pad 2)) ?\s)))
   'face 'mm-home-button
   'mouse-face 'highlight
   'help-echo help
   'follow-link t
   'action (lambda (_)
             (if (commandp action) (call-interactively action) (funcall action)))))

(defun mm-home--insert-grid (items)
  "Insert ITEMS, a list of (LABEL ACTION HELP), as rows of buttons."
  (let ((columns (mm-home--columns))
        (i 0))
    (dolist (item items)
      (when (and (> i 0) (zerop (% i columns)))
        (insert "\n\n"))
      (insert " ")
      (apply #'mm-home--button item)
      (insert " ")
      (setq i (1+ i)))
    (insert "\n")))

(defun mm-home--visible-actions (group)
  "Return the actions of GROUP whose predicate allows them."
  (seq-filter (lambda (a)
                (and (equal (car a) group)
                     (or (null (nth 3 a)) (funcall (nth 3 a)))))
              mm-home-actions))

(defun mm-home--insert-list (heading entries)
  "Insert HEADING and ENTRIES, a list of (LABEL ACTION HELP)."
  (when entries
    (insert "\n" (propertize heading 'face 'mm-home-heading) "\n\n")
    (dolist (entry entries)
      (insert "  ")
      (insert-text-button (car entry)
                          'action (let ((f (nth 1 entry))) (lambda (_) (funcall f)))
                          'follow-link t
                          'help-echo (nth 2 entry))
      (insert "\n"))))

(defun mm-home--file-label (file)
  "Return FILE as \"name  dir/\", cut to fit the window."
  (let ((dir (abbreviate-file-name (file-name-directory file))))
    (truncate-string-to-width
     (concat (file-name-nondirectory file) "  "
             (propertize dir 'face 'shadow))
     (max 10 (- (window-body-width) 4)) nil nil "…")))

(defun mm-home--recent-entries ()
  "Recent files as list entries."
  (mapcar (lambda (file)
            (list (mm-home--file-label file)
                  (lambda () (find-file file))
                  file))
          (seq-take (seq-filter #'file-exists-p recentf-list)
                    mm-home-recent-count)))

(defun mm-home--project-entries ()
  "Known projects as list entries."
  (mapcar (lambda (root)
            (list (abbreviate-file-name root)
                  (lambda () (let ((default-directory root))
                               (project-switch-project root)))
                  root))
          (seq-take (project-known-project-roots) 5)))

(defun mm-home-render ()
  "Draw the home screen in the current buffer."
  (let ((inhibit-read-only t)
        (pos (point)))
    (erase-buffer)
    (insert "\n " (propertize "Mobilemacs" 'face 'mm-home-title) "\n")
    (dolist (group mm-home-groups)
      (when-let* ((actions (mm-home--visible-actions group)))
        (when (equal group "Notes") (mm-home--resume))
        (insert "\n " (propertize group 'face 'mm-home-heading) "\n\n")
        (mm-home--insert-grid
         (mapcar (lambda (a)
                   (let ((command (nth 2 a)))
                     (list (nth 1 a)
                           (lambda () (call-interactively command))
                           (format "%s" command))))
                 actions))))
    (mm-home--insert-list "Recent files" (mm-home--recent-entries))
    (mm-home--insert-list "Projects" (mm-home--project-entries))
    (goto-char (min pos (point-max)))))

;;; The mode and command

(defvar-keymap mm-home-mode-map
  :parent special-mode-map
  "g" #'mm-home-refresh
  "TAB" #'forward-button
  "<backtab>" #'backward-button)

(define-derived-mode mm-home-mode special-mode "Home"
  "Major mode of the Mobilemacs home screen."
  (setq-local cursor-type nil
              truncate-lines t
              mm-touch-swipe-left-function #'ignore
              mm-touch-swipe-right-function #'previous-buffer)
  (add-hook 'window-size-change-functions #'mm-home--reflow nil t))

(defvar mm-home--last-columns nil
  "Columns used for the last drawing, per buffer.")

(defun mm-home--reflow (window)
  "Redraw the home screen in WINDOW if its width changed the grid."
  (with-current-buffer (window-buffer window)
    (with-selected-window window
      (let ((columns (mm-home--columns)))
        (unless (eql columns mm-home--last-columns)
          (setq-local mm-home--last-columns columns)
          (mm-home-render))))))

(defun mm-home-refresh ()
  "Redraw the home screen."
  (interactive)
  (mm-home-render))

(defun mm-home-buffer ()
  "Return the home screen buffer, drawn afresh."
  (let ((buffer (get-buffer-create "*Mobilemacs*")))
    (with-current-buffer buffer
      (unless (derived-mode-p 'mm-home-mode) (mm-home-mode))
      (mm-home-render)
      (goto-char (point-min)))
    buffer))

(defun mm-home ()
  "Show the Mobilemacs home screen."
  (interactive)
  (switch-to-buffer (mm-home-buffer))
  (delete-other-windows))

(setq initial-buffer-choice #'mm-home-buffer)

;;; Default actions

(defun mm-home-toggle-dark ()
  "Switch between the light and dark Modus themes."
  (interactive)
  (if (fboundp 'modus-themes-toggle)
      (let ((modus-themes-to-toggle '(modus-operandi modus-vivendi)))
        (call-interactively #'modus-themes-toggle))
    (load-theme (if (memq 'modus-operandi custom-enabled-themes)
                    'modus-vivendi 'modus-operandi)
                t)))

(defun mm-home-customize ()
  "Open the Mobilemacs settings."
  (interactive)
  (customize-group 'mobilemacs))

(defun mm-home-guide ()
  "Open the Mobilemacs README."
  (interactive)
  (view-file (expand-file-name "../README.md"
                               (file-name-directory (locate-library "mm-core")))))

(defun mm-home-text-bigger ()
  "Make text larger in every buffer."
  (interactive)
  (global-text-scale-adjust 1))

(defun mm-home-text-smaller ()
  "Make text smaller in every buffer."
  (interactive)
  (global-text-scale-adjust -1))

(defvar modus-themes-to-toggle)

(mm-home-add "Start" "Open" #'find-file)
(mm-home-add "Start" "Recent" #'recentf-open)
(mm-home-add "Start" "Buffers" #'switch-to-buffer)
(mm-home-add "Start" "Projects" #'project-switch-project)
(mm-home-add "Start" "Find text" #'project-find-regexp)
(mm-home-add "Start" "Bookmarks" #'bookmark-jump)
(mm-home-add "View" "Bigger" #'mm-home-text-bigger)
(mm-home-add "View" "Smaller" #'mm-home-text-smaller)
(mm-home-add "View" "Dark/Light" #'mm-home-toggle-dark)
(mm-home-add "View" "Split" #'split-window-below)
(mm-home-add "View" "One window" #'delete-other-windows)
(mm-home-add "Help" "Guide" #'mm-home-guide)
(mm-home-add "Help" "Settings" #'mm-home-customize)
(mm-home-add "Help" "Describe key" #'describe-key)

(mm-toolbar-add 20 'mm-home "Home" "home" #'mm-home "Home screen")

(provide 'mm-home)
;;; mm-home.el ends here
