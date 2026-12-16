;;; mm-home.el --- Mobilemacs: the home screen -*- lexical-binding: t; -*-

;;; Commentary:

;; Keep reading and quick capture on the first screen.  Project and
;; Git controls live in Projects.  Modules register tools with mm-home-add.

;;; Code:

(require 'mm-core)
(require 'mm-toolbar)
(require 'recentf)
(require 'project)
(declare-function mm-projects "mm-projects")

(require 'mm-ui)
(declare-function mm-library-open "mm-library")
(declare-function mm-notes-file-p "mm-notes")
(declare-function mm-sync-status "mm-sync")

(defvar mm-home-actions nil
  "Registered actions as (GROUP LABEL COMMAND PREDICATE).")

(defun mm-home-add (group label command &optional predicate)
  "Register a LABEL and COMMAND in GROUP, visible when PREDICATE succeeds."
  (setq mm-home-actions
        (append (seq-remove (lambda (a) (and (equal (car a) group)
                                             (equal (cadr a) label)))
                            mm-home-actions)
                (list (list group label command predicate)))))

(defun mm-home--visible-actions (group)
  "Return actions currently available in GROUP."
  (seq-filter (lambda (a)
                (and (equal (car a) group)
                     (or (null (nth 3 a)) (funcall (nth 3 a)))))
              mm-home-actions))

(defun mm-home--group (name)
  "Render available actions registered under NAME."
  (when-let* ((actions (mm-home--visible-actions name)))
    (mm-ui-section name)
    (mm-ui-actions (mapcar (lambda (a) (list (cadr a) (nth 2 a))) actions))))

(defun mm-home--resume ()
  "Offer recent files.  Skip network paths and expensive document providers."
  (let ((count 0))
    (catch 'enough
      (dolist (entry (delete-dups (mapcar #'expand-file-name recentf-list)))
        (let ((file entry))
          (when (and (not (file-remote-p file))
                     (not (string-prefix-p "/content/" file)) (file-regular-p file))
            (when (zerop count) (mm-ui-section "Continue"))
            (mm-ui-row (file-name-nondirectory file)
                       (file-name-nondirectory (directory-file-name (file-name-directory file)))
                       (lambda ()
                         (if (and (fboundp 'mm-library-open) (mm-notes-file-p file))
                             (mm-library-open file)
                           (find-file file))))
            (when (= (cl-incf count) 3) (throw 'enough t))))))))

(defvar-keymap mm-home-mode-map
  :parent special-mode-map
  "g" #'mm-home-refresh
  "TAB" #'forward-button
  "<backtab>" #'backward-button)

(define-derived-mode mm-home-mode special-mode "Home"
  "Start reading, capturing or browsing."
  (setq-local mm-ui-tab 'home))

(defun mm-home-render ()
  "Keep the most common phone actions on the first screen."
  (let ((inhibit-read-only t))
    (erase-buffer)
    (mm-ui-heading "Mobilemacs" (format-time-string "%A, %B %e"))
    (mm-ui-actions '(("Find note" mm-notes-find) ("Search" mm-notes-search)))
    (mm-ui-section "Today")
    (mm-ui-actions '(("Capture" mm-notes-capture) ("Add task" mm-notes-add-task)))
    (mm-ui-row "Notes and agenda"
               (if (fboundp 'mm-sync-status) (mm-sync-status) "Open daily notes and tasks")
               'mm-notes-panel)
    (mm-home--resume)
    (mm-ui-section "Workspace")
    (mm-ui-actions '(("Open file" find-file) ("Buffers" switch-to-buffer)
                     ("Projects" mm-projects) ("More" mm-home-more)))
    (goto-char (point-min))))

(defun mm-home-more ()
  "Show less frequent file, agent, appearance and help actions."
  (interactive)
  (switch-to-buffer (get-buffer-create "*Mobilemacs tools*"))
  (mm-home-mode)
  (let ((inhibit-read-only t))
    (erase-buffer)
    (mm-ui-heading "Tools")
    (mm-ui-actions '(("Back" mm-home) ("M-x" execute-extended-command)
                     ("Keyboard" mm-keyboard-show) ("Extra keys" mm-keyboard-toggle-key-row)))
    (dolist (name '("Start" "Read" "Review" "View" "Help"))
      (mm-home--group name))
    (goto-char (point-min))))

(defun mm-home-refresh ()
  "Redraw the active Home page."
  (interactive)
  (if (equal (buffer-name) "*Mobilemacs tools*") (mm-home-more) (mm-home-render)))

(defun mm-home-buffer ()
  "Return the home buffer, drawn afresh."
  (let ((buffer (get-buffer-create "*Mobilemacs*")))
    (with-current-buffer buffer
      (unless (derived-mode-p 'mm-home-mode) (mm-home-mode))
      (mm-home-render))
    buffer))

(defun mm-home ()
  "Show Home."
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
(mm-home-add "Start" "Projects" #'mm-projects)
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
