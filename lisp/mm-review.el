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
;;; Code:

(require 'mm-core)
(require 'mm-platform)
(require 'mm-modeline)
(require 'mm-ui)
(require 'eieio)

(declare-function magit-status "magit-status")
(declare-function magit-dispatch "magit")
(declare-function magit-refresh "magit-mode")
(declare-function magit-section-toggle "magit-section")
(declare-function magit-current-section "magit-section")
(declare-function magit-section-content-p "magit-section")
(declare-function mm-notes-directory "mm-notes")
(declare-function mm-sync-now "mm-sync")
(declare-function mm-agent-review-diff "mm-agent")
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
  (mm-mode-line-add-button "Refresh" #'magit-refresh "Refresh"))

(add-hook 'magit-mode-hook #'mm-review--magit-buttons)

;;; Local repositories

(defun mm-review-local-p (root)
  "Allow Git only in a local directory outside provider-owned storage."
  (let ((dir (file-name-as-directory (expand-file-name root))))
    (and (not (file-remote-p dir))
         (let ((provider (if (fboundp 'mm-project-provider-p)
                             #'mm-project-provider-p
                           (lambda (path)
                             (or (string-prefix-p "/content/" path)
                                 (string-match-p "/Android/media/com\\.maneeshacooray\\.gitling/"
                                                 path))))))
           (not (or (funcall provider dir) (funcall provider (file-truename dir))))))))

(defun mm-review--root (&optional directory)
  "Resolve DIRECTORY to a local worktree, prompting from Home."
  (let ((dir (or directory
                 (and (derived-mode-p 'mm-home-mode)
                      (read-directory-name "Git checkout: " nil nil t))
                 default-directory)))
    (unless (mm-review-local-p dir)
      (user-error "Use Gitling or choose a local Git checkout"))
    (unless (mm-review-git-p) (user-error "Install Git in Termux first"))
    (file-name-as-directory
     (file-truename (or (locate-dominating-file dir ".git")
                        (user-error "No Git worktree in %s" dir))))))

(defun mm-review--environment ()
  "Use Termux's Git identity and authentication without changing Emacs HOME."
  (let ((process-environment (copy-sequence process-environment)))
    (when-let* ((home (mm-termux-home)))
      (setenv "HOME" (directory-file-name home)))
    (setenv "GIT_TERMINAL_PROMPT" "0")
    process-environment))

(defun mm-review--git (&rest args)
  "Run local Git ARGS in the caller's worktree and return its output."
  (let ((process-environment (mm-review--environment)))
    (with-temp-buffer
      (unless (equal 0 (apply #'process-file "git" nil t nil
                              "--literal-pathspecs" "-c" "color.ui=false" args))
        (user-error "%s" (string-trim (buffer-string))))
      (buffer-string))))

(defun mm-review--state ()
  "Return the branch header and NUL-safe list of XY status records."
  (split-string (mm-review--git "status" "--porcelain=v1" "--branch" "-z"
                                "--no-renames" "--untracked-files=all") "\0" t))

(defun mm-review--managed-p (root)
  "Check whether automatic notes sync manages ROOT."
  (and (fboundp 'mm-sync-enabled-p) (mm-sync-enabled-p)
       (fboundp 'mm-notes-directory) (file-equal-p root (mm-notes-directory))))

(defvar mm-review--jobs (make-hash-table :test #'equal))

(defun mm-review-busy-p (root)
  "Return non-nil while a network command is running in ROOT."
  (when-let* ((job (gethash (file-name-as-directory (file-truename root))
                            mm-review--jobs)))
    (process-live-p job)))

(defun mm-review--check-write ()
  "Prevent competing manual writes or edits to a repository managed by sync."
  (when (mm-review--managed-p default-directory)
    (user-error "Disable notes sync before making manual Git changes"))
  (when (or (mm-review-busy-p default-directory)
            (and (fboundp 'mm-sync-busy-p) (mm-sync-busy-p default-directory)))
    (user-error "Git is busy in this project")))

(defun mm-review--output (name text)
  "Display TEXT for NAME, retaining the working directory for navigation."
  (let ((root default-directory)
        (buffer (get-buffer-create (format "*Git %s · %s*" name default-directory))))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert text)
        (goto-char (point-min))
        (if (equal name "diff") (diff-mode) (special-mode))
        (read-only-mode 1)
        ;; Output is a document.  Keep Back and Project visible below it.
        (setq-local default-directory root)
        (visual-line-mode 1)
        (mm-mode-line-add-button "Project" #'mm-review-status "Return to Git")))
    (switch-to-buffer buffer)))

(defun mm-review-status ()
  "Open a Git worktree from Home or refresh the current project."
  (interactive)
  (mm-review-project (mm-review--root)))

(defun mm-review-diff ()
  "Show both staged and unstaged changes in the current project."
  (interactive)
  (let* ((default-directory (mm-review--root))
         (args '("diff" "--no-ext-diff" "--no-textconv"))
         (staged (apply #'mm-review--git (append args '("--cached"))))
         (work (apply #'mm-review--git args)))
    (if (and (string-empty-p staged) (string-empty-p work))
        (message "No tracked changes")
      (mm-review--output "diff" (concat "Staged\n" staged "\nUnstaged\n" work)))))

(defun mm-review-log ()
  "Show recent commits."
  (interactive)
  (let ((default-directory (mm-review--root)))
    (mm-review--output "history" (mm-review--git "log" "-30" "--oneline"))))

(defun mm-review-stage ()
  "Select and stage one changed path including its full on-disk contents."
  (interactive)
  (let ((default-directory (mm-review--root)))
    (mm-review--check-write)
    (let* ((files (cl-loop for entry in (cdr (mm-review--state))
                           unless (= (aref entry 1) ?\s) collect (substring entry 3)))
           (file (if files (completing-read "Stage file: " files nil t)
                   (user-error "No unstaged changes"))))
      (when (and (member file files) (yes-or-no-p (format "Stage all changes to %s?" file)))
        (mm-review--check-write)
        (mm-review--git "add" "--" file)
        (mm-review-status)))))

(defun mm-review-commit ()
  "Commit only staged changes after showing their paths."
  (interactive)
  (let* ((default-directory (mm-review--root))
         (files (mm-review--git "diff" "--cached" "--name-status")))
    (mm-review--check-write)
    (when (string-empty-p files) (user-error "Stage changes first"))
    (let ((summary (read-string "Commit message: ")))
      (when (and (not (string-blank-p summary))
                 (yes-or-no-p (format "Commit staged changes?\n%s" files)))
        (mm-review--check-write)
        (mm-review--git "commit" "-m" summary)
        (mm-review-status)))))

(defun mm-review--network (pull)
  "Run a fast-forward PULL or ordinary push for this branch in the background."
  (let* ((default-directory (mm-review--root))
         (branch (string-trim (mm-review--git "branch" "--show-current")))
         (verb (if pull "pull" "push")))
    (mm-review--check-write)
    (when (string-empty-p branch) (user-error "Check out a branch first"))
    (when (and pull
               (or (cdr (mm-review--state))
                   (seq-some (lambda (buf)
                               (and (buffer-file-name buf) (buffer-modified-p buf)
                                    (file-in-directory-p (buffer-file-name buf) default-directory)))
                             (buffer-list))))
      (user-error "Save and commit local changes before pulling"))
    (pcase-let* ((`(,remote ,ref)
                  (split-string (string-trim (mm-review--git
                                             "for-each-ref"
                                             "--format=%(upstream:remotename) %(upstream:remoteref)"
                                             (concat "refs/heads/" branch))) " ")))
      (unless (and remote ref (string-prefix-p "refs/heads/" ref))
        (user-error "Configure an upstream for %s first" branch))
      (when (yes-or-no-p (format "%s %s %s %s/%s?" (capitalize verb) branch
                                 (if pull "from" "to") remote
                                 (string-remove-prefix "refs/heads/" ref)))
        (mm-review--check-write)
        (let ((process-environment (mm-review--environment))
              (root default-directory)
              (args (if pull
                        (list "pull" "--ff-only" "--no-rebase" "--no-autostash" "--" remote ref)
                      (list "push" "--no-force" "--" remote
                            (concat "refs/heads/" branch ":" ref)))))
          (mm-review--output verb (format "Git %s · %s\n\n" verb branch))
          (goto-char (point-max))
          (puthash root
                   (make-process
                    :name (concat "mm-" verb) :buffer (current-buffer)
                    :connection-type 'pipe :command (cons "git" args)
                    :sentinel
                    (lambda (process event)
                      (when (memq (process-status process) '(exit signal))
                        (when (eq (gethash root mm-review--jobs) process)
                          (remhash root mm-review--jobs))
                        (message "Git %s %s" verb (string-trim event)))))
                   mm-review--jobs))))))

(defun mm-review-pull ()
  "Fast-forward the current branch if clean."
  (interactive)
  (mm-review--network t))

(defun mm-review-push ()
  "Push just the current branch to its upstream without forcing."
  (interactive)
  (mm-review--network nil))

(defun mm-review-magit ()
  "Open optional Magit for the active project."
  (interactive)
  (let ((default-directory (mm-review--root)))
    (mm-review--check-write)
    (unless (mm-review-magit-p) (user-error "Magit is unavailable"))
    (magit-status default-directory)))

(defun mm-review-select ()
  "Switch the Git panel to a different local worktree."
  (interactive)
  (call-interactively #'mm-review-project))

(defun mm-review-project (root)
  "Show current branch, changes and manual Git actions for ROOT."
  (interactive "DGit checkout: ")
  (let* ((dir (mm-review--root root))
         (state (let ((default-directory dir)) (mm-review--state)))
         (managed (mm-review--managed-p dir)))
    (switch-to-buffer (get-buffer-create "*Git project*"))
    (special-mode)
    (setq-local default-directory dir mm-ui-tab 'projects)
    (let ((inhibit-read-only t))
      (erase-buffer)
      (mm-ui-heading (file-name-nondirectory (directory-file-name dir))
                     (substring (car state) 3))
      (mm-ui-actions
       (append '(("Refresh" mm-review-status) ("Switch repo" mm-review-select)
                 ("Diff" mm-review-diff) ("Log" mm-review-log))
               (when (fboundp 'mm-agent-review-diff) '(("Review diff" mm-agent-review-diff)))))
      (if managed
          (mm-ui-actions '(("Sync now" mm-sync-now)))
        (mm-ui-actions '(("Stage" mm-review-stage) ("Commit" mm-review-commit)
                         ("Pull" mm-review-pull) ("Push" mm-review-push)
                         ("Magit" mm-review-magit))))
      (mm-ui-section (if (cdr state) "Changes" "Working tree clean"))
      (dolist (entry (cdr state))
        (let* ((name (substring entry 3)) (file (expand-file-name name dir)))
          (mm-ui-row name
                     (cond ((member (substring entry 0 2) '("DD" "AU" "UD" "UA" "DU" "AA" "UU"))
                            "Conflict")
                           ((string-prefix-p "??" entry) "Untracked")
                           ((= (aref entry 0) ?\s) "Unstaged")
                           ((= (aref entry 1) ?\s) "Staged")
                           (t "Staged and unstaged"))
                     (lambda () (interactive)
                       (if (file-exists-p file) (find-file file) (mm-review-diff))))))
      (goto-char (point-min)))))

(with-eval-after-load 'mm-home
  (mm-home-add "Review" "Git status" #'mm-review-status)
  (mm-home-add "Review" "Changes" #'mm-review-diff)
  (mm-home-add "Review" "History" #'mm-review-log))

(provide 'mm-review)
;;; mm-review.el ends here
