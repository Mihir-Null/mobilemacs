;;; mm-projects.el --- Browse local checkouts and Gitling grants -*- lexical-binding: t; -*-

;;; Code:

(require 'project)
(require 'mm-library)
(require 'mm-ui)

(declare-function mm-review-project "mm-review")
(declare-function android-request-directory-access "androidfns.c")

(defcustom mm-project-folders nil
  "Directories pinned in the project picker, including non-Git folders."
  :type '(repeat directory)
  :group 'mobilemacs)

(defvar mm-project-root nil
  "Last selected project directory, independent of the primary notes folder.")

(defconst mm-projects--grants "/content/storage/com.maneeshacooray.gitling.documents/")
(defconst mm-projects--media "/storage/emulated/0/Android/media/com.maneeshacooray.gitling/repo/")

(defun mm-project-provider-p (root)
  "Non-nil for virtual ROOTs or Gitling-managed shared storage.
Gitling's document provider hides .git, and Gitling owns Git writes to
its shared-media checkouts too."
  (when root
    (let ((path (file-name-as-directory (expand-file-name root))))
      (or (string-prefix-p "/content/" path)
          (string-match-p "/Android/media/com\\.maneeshacooray\\.gitling/" path)))))

(defun mm-projects--children (dir)
  "Read only immediate, visible directories in DIR, tolerating lost grants."
  (condition-case nil
      (seq-filter #'file-directory-p (directory-files dir t "\\`[^.]"))
    (file-error nil)))

(defun mm-projects--gitling ()
  "Discover Gitling trees already shared by the user."
  (let* ((grants (mm-projects--children mm-projects--grants))
         (root (expand-file-name "root" mm-projects--grants)))
    ;; A grant to Gitling's root exposes children under their real names.
    ;; Individual grants use opaque IDs, e.g. repo:7.
    (append (if (member root grants) (mm-projects--children root) grants)
            (mm-projects--children mm-projects--media))))

(defun mm-projects--termux ()
  "Find checkouts directly in the paired Termux home or its Projects folder."
  (when-let* ((home (mm-termux-home)))
    (seq-filter
     (lambda (dir) (or (equal (file-name-nondirectory dir) "quantum-notes")
                       (file-exists-p (expand-file-name ".git" dir))))
     (append (mm-projects--children home)
             (mm-projects--children (expand-file-name "Projects/" home))))))

(defun mm-projects-roots ()
  "Known, pinned and discovered project roots, without network access."
  (let ((paths (append mm-project-folders (mm-projects--termux)
                       (when (mm-android-p) (mm-projects--gitling))
                       (project-known-project-roots))))
    (delete-dups
     (cl-loop for dir in paths
              unless (file-remote-p dir)
              when (file-directory-p dir)
              collect (file-name-as-directory (expand-file-name dir))))))

(defun mm-projects-grant ()
  "Open Android's folder picker.  Return to Projects to see the new tree."
  (interactive)
  (unless (fboundp 'android-request-directory-access)
    (user-error "Android folder grants are unavailable here"))
  (android-request-directory-access)
  (message "Choose Gitling and a folder, then refresh Projects"))

(defun mm-projects-add (dir)
  "Pin DIR without changing the notes directory or enabling sync."
  (interactive (list (read-directory-name "Project folder: " (mm-termux-home) nil t)))
  (unless (and (not (file-remote-p dir)) (file-directory-p dir))
    (user-error "Choose a local project folder"))
  (setq dir (file-name-as-directory (expand-file-name dir)))
  (unless (member dir mm-project-folders)
    (customize-save-variable 'mm-project-folders (cons dir mm-project-folders)))
  (mm-projects-open dir))

(defun mm-projects--name (root)
  "Display name of ROOT."
  (file-name-nondirectory (directory-file-name root)))

(defun mm-projects--screen (name title &optional subtitle root)
  "Open screen NAME with TITLE and optional SUBTITLE in ROOT."
  (switch-to-buffer (get-buffer-create name))
  (special-mode)
  (setq-local mm-ui-tab 'projects cursor-type nil)
  (when root (setq default-directory root))
  (visual-line-mode 1)
  (erase-buffer)
  (mm-ui-heading title subtitle))

(defun mm-projects ()
  "Choose an existing project or give Emacs access to another one."
  (interactive)
  (let ((inhibit-read-only t)
        (roots (mm-projects-roots)))
    (mm-projects--screen "*Projects*" "Projects")
    (mm-ui-actions (append '(("Add folder" mm-projects-add))
                           (when (fboundp 'android-request-directory-access)
                             '(("Gitling" mm-projects-grant)))
                           '(("Refresh" mm-projects))))
    (mm-ui-section (if roots "Folders" "Add a folder to get started"))
    (dolist (path roots)
      (let ((root path))
        (mm-ui-row (mm-projects--name root)
                   (if (string-prefix-p mm-projects--grants root)
                       "Gitling" (mm-ui-path root))
                   (lambda () (interactive) (mm-projects-open root)))))
    (goto-char (point-min))))

(defvar mm-projects--visited nil
  "Projects opened this session, so existing readers survive a switch.")

(defun mm-projects--note-root ()
  "Return the visited project containing this note, outside global Library."
  (when (and buffer-file-name (string-suffix-p ".org" buffer-file-name)
             (not (file-remote-p buffer-file-name))
             (not (mm-notes-file-p buffer-file-name)))
    (seq-find (lambda (root)
                (and (string-prefix-p root buffer-file-name)
                     (file-in-directory-p buffer-file-name root)
                     (not (mm-notes--excluded-p buffer-file-name root))))
              mm-projects--visited)))

(defmacro mm-projects--with-notes (root &rest body)
  "Use ROOT's isolated index during BODY, preserving Notes and its agenda."
  (declare (indent 1))
  `(let* ((mm-notes-directory ,root)
          (mm-notes-extra-directories nil)
          (mm-notes--index (make-hash-table :test #'equal))
          (mm-notes--index-file
           (mm-var-file (concat "project-" (secure-hash 'sha256 mm-notes-directory) ".eld")))
          (org-id-locations (make-hash-table :test #'equal))
          (org-id-locations-file (concat mm-notes--index-file ".ids"))
          (org-id-files nil)
          (org-agenda-files nil))
     (cl-pushnew mm-notes-directory mm-projects--visited :test #'equal)
     (mm-notes--load-index)
     ,@body))

(defun mm-projects--reader (fn &rest args)
  "Include this project's notes only while FN builds the reader.
Never set a buffer-local notes directory, which would affect saves."
  (let* ((root (mm-projects--note-root))
         (mm-notes-extra-directories
          (if root (cons root mm-notes-extra-directories) mm-notes-extra-directories)))
    (apply fn args)))

(dolist (fn '(mm-read--wanted-p mm-read--render mm-library--actions))
  (advice-add fn :around #'mm-projects--reader))

(defun mm-projects--id-file (id)
  "Check this project's index for ID before Org's usual lookup."
  (when-let* ((root (mm-projects--note-root)))
    (mm-projects--with-notes root
      (mm-notes-update-index)
      (gethash id org-id-locations))))

(advice-add 'org-id-find-id-file :before-until #'mm-projects--id-file)

(defun mm-projects--backlinks (fn)
  "List backlinks with FN inside the current note's own project."
  (if-let* ((root (mm-projects--note-root)))
      (mm-projects--with-notes root (funcall fn))
    (funcall fn)))

(advice-add 'mm-notes-backlinks :around #'mm-projects--backlinks)

(defun mm-projects--search (root)
  "Search ROOT, keeping virtual paths out of subprocesses."
  (let ((query (read-string "Search project notes: ")))
    (when (string-empty-p query) (user-error "Enter a search term"))
    (mm-projects--with-notes root
      (if (mm-project-provider-p root)
          (progn (mm-notes-update-index) (mm-notes--lisp-search query root))
        (mm-notes-search query)))))

(defun mm-projects--library (root)
  "Browse ROOT's notes without changing capture or global Library actions."
  (mm-projects--with-notes root
    (mm-notes-update-index)
    (let ((inhibit-read-only t) rows)
      (mm-projects--screen "*Project notes*" "Library" (mm-projects--name root) root)
      (mm-ui-actions (mm-projects--note-actions root))
      (when (zerop (hash-table-count mm-notes--index))
        (mm-ui-section "No Org notes in this folder"))
      (maphash (lambda (file entry) (push (cons (plist-get entry :title) file) rows))
               mm-notes--index)
      (dolist (row (sort rows (lambda (a b) (string-lessp (car a) (car b)))))
        (let ((file (cdr row)))
          (mm-ui-row (car row) (file-relative-name file root)
                     (lambda () (interactive)
                       (mm-projects--with-notes root (mm-library-open file))))))
      (goto-char (point-min)))))

(defun mm-projects--note-actions (root)
  "Build project-scoped Find note and Search commands for ROOT."
  (list (list "Find note" (lambda () (interactive)
                            (mm-projects--with-notes root (mm-notes-find))))
        (list "Search" (lambda () (interactive) (mm-projects--search root)))))

(defun mm-projects-open (root)
  "Show available file, note and version control actions for ROOT."
  (interactive "DProject: ")
  (unless (and (not (file-remote-p root)) (file-directory-p root))
    (user-error "Folder unavailable.  Refresh Projects or renew its grant"))
  (setq root (file-name-as-directory (expand-file-name root)))
  (setq mm-project-root root)
  (setq mm-projects--visited (cons root (delete root mm-projects--visited)))
  (let ((inhibit-read-only t)
        (provider (mm-project-provider-p root)))
    (mm-projects--screen "*Project*" (mm-projects--name root)
                         (if provider "Manage Git in the source app" (mm-ui-path root))
                         root)
    (mm-ui-actions
     (append (list (list "Files" (lambda () (interactive) (dired root)))
                   (list "Library" (lambda () (interactive) (mm-projects--library root))))
             (mm-projects--note-actions root)
             (when (and (not provider) (fboundp 'mm-review-project)
                        (file-exists-p (expand-file-name ".git" root)))
               (list (list "Git" (lambda () (interactive) (mm-review-project root)))))
             '(("Projects" mm-projects))))
    (goto-char (point-min))))

(provide 'mm-projects)
;;; mm-projects.el ends here
