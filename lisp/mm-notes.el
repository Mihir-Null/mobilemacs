;;; mm-notes.el --- Mobilemacs: Org notes from the desktop configuration -*- lexical-binding: t; -*-

;;; Commentary:

;; Reads and extends the notes written with the desktop configuration
;; (Helheim: org-node and org-mem, Denote-style IDs).  The conventions
;; kept here are the ones that make the same files work on both sides:
;;
;; - IDs are timestamps, "%Y%m%dT%H%M%S" (`org-id-method' `ts'), and links
;;   between notes are [[id:...]] links.
;; - New notes are files named TIMESTAMP--slug.org holding an ID drawer
;;   and a #+title, like `org-node-new-file' makes them.
;; - Daily notes are daily/YYYY-MM-DD.org with the same header.
;; - Attachments live in org-attach/YEAR/ID/.
;;
;; The desktop indexes notes with org-mem, which parses files in many
;; child Emacs processes.  Whether the Android port can start those is
;; not known, so this module keeps its own small index instead: one
;; regexp pass per file, cached on disk with each file's modification
;; time, so only changed files are read again.  The index feeds:
;;
;;   `org-id-locations'   so [[id:...]] links open
;;   `mm-notes-find'      find or create a note by title
;;   `mm-notes-backlinks' the notes that link to this one
;;   `org-agenda-files'   only files with tasks or dates
;;
;; Nothing here needs a package or an external program; search uses
;; ripgrep when Termux provides it.

;;; Code:

(require 'mm-core)
(require 'mm-platform)
(require 'cl-lib)
(require 'org)
(require 'org-id)
(require 'org-capture)
(require 'org-attach)
(require 'grep)

(declare-function mm-home-add "mm-home")
(declare-function mm-library-open "mm-library" (file &optional pos))

;;; Where the notes are

(defcustom mm-notes-directory
  (cond ((mm-termux-home) (expand-file-name "Notes/" (mm-termux-home)))
        ((and (stringp org-directory) (file-directory-p org-directory))
         org-directory)
        (t (expand-file-name "org/" mm-storage-root)))
  "Primary notes directory for capture, daily notes and attachments."
  :type 'directory
  :group 'mobilemacs)

(defcustom mm-notes-extra-directories
  (when-let* ((home (mm-termux-home)))
    (list (expand-file-name "quantum-notes/" home)))
  "Other Org repositories to browse and search.  Missing roots are skipped."
  :type '(repeat directory)
  :group 'mobilemacs)

(defcustom mm-notes-id-format "%Y%m%dT%H%M%S"
  "Timestamp format of IDs and of new file names (Denote style)."
  :type 'string
  :group 'mobilemacs)

(defcustom mm-notes-excluded-regexp
  (concat "/\\.\\|/\\(?:org-attach\\|ltximg\\|node_modules\\|_extensions"
          "\\|_freeze\\|_site\\|_book\\|[^/]*_files\\|[^/]*_cache\\)/")
  "Files whose path matches this regexp are not indexed."
  :type 'regexp
  :group 'mobilemacs)

(defun mm-notes-directory ()
  "Return the notes directory as an absolute directory name."
  (file-name-as-directory (expand-file-name mm-notes-directory)))

(defun mm-notes-roots ()
  "Return existing notes directories, primary first, as absolute names."
  (delete-dups
   (cl-loop for dir in (cons mm-notes-directory mm-notes-extra-directories)
            when (file-directory-p dir)
            collect (file-name-as-directory (expand-file-name dir)))))

(defun mm-notes--excluded-p (file root)
  "Check exclusions on FILE relative to ROOT, including a leading slash."
  (string-match-p mm-notes-excluded-regexp (concat "/" (file-relative-name file root))))

(defun mm-notes-file-p (file)
  "Return non-nil if FILE is an Org note under a configured root."
  (and file (string-suffix-p ".org" file)
       (seq-some (lambda (root)
                   (and (file-in-directory-p file root)
                        (not (mm-notes--excluded-p file root))))
                 (mm-notes-roots))))

(defun mm-notes-set-directory (directory)
  "Use DIRECTORY for notes from now on, and save that choice."
  (interactive "DNotes folder: ")
  (customize-save-variable 'mm-notes-directory (file-name-as-directory directory))
  (mm-notes--apply-directory)
  (mm-notes-update-index t))

(defun mm-notes--apply-directory ()
  "Point Org at `mm-notes-directory'."
  (setq org-directory (mm-notes-directory)
        org-attach-id-dir (expand-file-name "org-attach/" (mm-notes-directory))
        org-default-notes-file (mm-notes-daily-file)))

;;; Desktop-compatible Org settings

(defun mm-notes-attach-folder (id)
  "Attachment folder of a timestamp ID: YEAR/ID, as on the desktop."
  (when (< 4 (length id))
    (format "%s/%s" (substring id 0 4) id)))

(setq org-id-method 'ts
      org-id-ts-format mm-notes-id-format
      org-id-link-to-org-use-id 'create-if-interactive
      org-id-locations-file (mm-var-file "org-id-locations")
      org-attach-id-to-path-function-list '(mm-notes-attach-folder
                                            org-attach-id-uuid-folder-format
                                            identity)
      org-attach-dir-relative t
      org-attach-method 'mv)

;;; The index

(defvar mm-notes--index (make-hash-table :test #'equal)
  "File -> plist with mtime, title, file ID, nodes, links and agenda flag.
NODES is a list of (ID TITLE POSITION); LINKS of (TARGET-ID . POSITION).")

(defvar mm-notes--index-file (mm-var-file "mm-notes-index.eld")
  "Where the index is saved between sessions.")

(defconst mm-notes--heading-re "^\\(\\*+\\)[ \t]+\\(.*\\)$")

(defconst mm-notes--drawer-id-re
  (concat "\\(?:[ \t]*\\(?:SCHEDULED\\|DEADLINE\\|CLOSED\\):.*\n\\)?"
          "[ \t]*:PROPERTIES:[ \t]*\n"
          "\\(?:[ \t]*:.*\n\\)*?"
          "[ \t]*:ID:[ \t]+\\(\\S-+\\)")
  "Matches the ID in a property drawer right after a heading line.")

(defconst mm-notes--agenda-re
  (concat "^\\*+[ \t]+\\(?:TODO\\|NEXT\\|WAIT\\|HOLD\\|STRT\\)\\b"
          "\\|<[0-9]\\{4\\}-[0-9]\\{2\\}-[0-9]\\{2\\}")
  "Text that makes a file worth showing in the agenda.")

(defun mm-notes--clean-heading (text)
  "Return heading TEXT without TODO keyword, tags and link markup."
  (let ((case-fold-search nil))
    (setq text (replace-regexp-in-string "[ \t]+:[[:alnum:]_@#%:]+:[ \t]*\\'" "" text))
    (setq text (replace-regexp-in-string
                "\\`\\(?:TODO\\|NEXT\\|DONE\\|WAIT\\|HOLD\\|STRT\\|CANCELED\\|CANCELLED\\)[ \t]+"
                "" text))
    (setq text (replace-regexp-in-string "\\`\\[#.\\][ \t]+" "" text))
    (org-link-display-format text)))

(defun mm-notes--scan-buffer (file)
  "Scan the current buffer, the contents of FILE, for the index."
  (let ((case-fold-search t)
        nodes links title first-heading file-id)
    (goto-char (point-min))
    (setq first-heading (if (re-search-forward "^\\*+[ \t]" nil t)
                            (match-beginning 0)
                          (point-max)))
    (goto-char (point-min))
    (when (re-search-forward "^#\\+title:[ \t]*\\(.*\\)$" first-heading t)
      (setq title (string-trim (match-string-no-properties 1))))
    (when (string-empty-p (or title ""))
      (setq title (file-name-base file)))
    ;; A file-level node: an ID drawer before the first heading.
    (goto-char (point-min))
    (when (re-search-forward "^[ \t]*:ID:[ \t]+\\(\\S-+\\)" first-heading t)
      (setq file-id (match-string-no-properties 1))
      (push (list file-id title 1) nodes))
    ;; Heading nodes.
    (goto-char (point-min))
    (let ((case-fold-search nil))
      (while (re-search-forward mm-notes--heading-re nil t)
        (let ((heading (match-string-no-properties 2))
              (pos (match-beginning 0)))
          (save-excursion
            (forward-line 1)
            (when (looking-at mm-notes--drawer-id-re)
              (push (list (match-string-no-properties 1)
                          (mm-notes--clean-heading heading)
                          pos)
                    nodes))))))
    ;; Outgoing links.
    (goto-char (point-min))
    (while (re-search-forward "\\[\\[id:\\([^]\n]+\\)\\]" nil t)
      (push (cons (match-string-no-properties 1) (match-beginning 0)) links))
    (goto-char (point-min))
    (list :title title :file-id file-id :nodes (nreverse nodes)
          :links (nreverse links)
          :agenda (and (re-search-forward mm-notes--agenda-re nil t) t))))

(defun mm-notes--scan-file (file)
  "Return the index entry for FILE, read from disk."
  (with-temp-buffer
    (insert-file-contents file)
    (append (list :mtime (file-attribute-modification-time (file-attributes file)))
            (mm-notes--scan-buffer file))))

(defun mm-notes--files ()
  "Return Org files across roots, pruning generated directories early."
  (delete-dups
   (cl-loop for root in (mm-notes-roots)
            append (seq-remove
                    (lambda (file) (mm-notes--excluded-p file root))
                    (directory-files-recursively
                     root "\\.org\\'" nil
                     (lambda (dir)
                       (not (mm-notes--excluded-p (file-name-as-directory dir) root))))))))

(defun mm-notes--load-index ()
  "Read the saved index, if any."
  (when (file-readable-p mm-notes--index-file)
    (with-temp-buffer
      (insert-file-contents mm-notes--index-file)
      (let ((data (ignore-errors (read (current-buffer)))))
        (when (hash-table-p data)
          (setq mm-notes--index data))))))

(defun mm-notes--save-index ()
  "Write the index to disk."
  (with-temp-file mm-notes--index-file
    (let ((print-length nil) (print-level nil))
      (prin1 mm-notes--index (current-buffer)))))

(defun mm-notes--register-ids (file entry)
  "Tell org-id where the IDs of FILE's index ENTRY live."
  (dolist (node (plist-get entry :nodes))
    (org-id-add-location (car node) file)))

(defun mm-notes--forget-ids (file entry)
  "Drop IDs previously registered from FILE's old ENTRY."
  (when (hash-table-p org-id-locations)
    (dolist (node (plist-get entry :nodes))
      (when (equal (gethash (car node) org-id-locations) (abbreviate-file-name file))
        (remhash (car node) org-id-locations)))))

(defun mm-notes-update-index (&optional force)
  "Bring the notes index up to date; with FORCE, rescan every file.
Return the number of files read."
  (interactive "P")
  (let ((files (mm-notes--files))
        (removed nil)
        (read 0))
    (dolist (file files)
      (let ((entry (gethash file mm-notes--index))
            (mtime (file-attribute-modification-time (file-attributes file))))
        ;; An old cache entry without a title needs a one-time refresh.
        (unless (and (not force) (plist-get entry :title)
                     (time-equal-p mtime (plist-get entry :mtime)))
          (mm-notes--forget-ids file entry)
          (setq entry (mm-notes--scan-file file)
                read (1+ read))
          (puthash file entry mm-notes--index))))
    ;; Forget deleted files.
    (let ((alive (make-hash-table :test #'equal)))
      (dolist (f files) (puthash f t alive))
      (dolist (f (hash-table-keys mm-notes--index))
        (unless (gethash f alive)
          (mm-notes--forget-ids f (gethash f mm-notes--index))
          (remhash f mm-notes--index)
          (setq removed t))))
    (unless (hash-table-p org-id-locations)
      (setq org-id-locations (make-hash-table :test #'equal)))
    (maphash #'mm-notes--register-ids mm-notes--index)
    (setq org-agenda-files (mm-notes--agenda-files))
    (when (or removed (> read 0)) (mm-notes--save-index))
    (when (called-interactively-p 'interactive)
      (message "Notes: %d files, %d read" (hash-table-count mm-notes--index) read))
    read))

(defun mm-notes--after-save ()
  "Update the index entry of a saved note."
  (when (mm-notes-file-p buffer-file-name)
    (let ((entry (save-excursion
                   (save-restriction
                     (widen)
                     (append (list :mtime (file-attribute-modification-time
                                           (file-attributes buffer-file-name)))
                             (mm-notes--scan-buffer buffer-file-name))))))
      (mm-notes--forget-ids buffer-file-name (gethash buffer-file-name mm-notes--index))
      (puthash buffer-file-name entry mm-notes--index)
      (mm-notes--register-ids buffer-file-name entry)
      (setq org-agenda-files (mm-notes--agenda-files)))))

(add-hook 'after-save-hook #'mm-notes--after-save)

;;; Queries

(defun mm-notes-nodes ()
  "Return (TITLE ID FILE POSITION) for every note and identified heading.
An ordinary Org file without its own ID has a nil ID, even if individual
headings have IDs.  Only genuine IDs are registered with Org."
  (let (result)
    (maphash (lambda (file entry)
               (unless (plist-get entry :file-id)
                 (push (list (plist-get entry :title) nil file 1) result))
               (dolist (node (plist-get entry :nodes))
                 (push (list (nth 1 node) (nth 0 node) file (nth 2 node)) result)))
             mm-notes--index)
    (sort result (lambda (a b) (string< (car a) (car b))))))

(defun mm-notes--node-at (file pos)
  "Return the index node of FILE that contains POS, or the file's node."
  (let ((best nil))
    (dolist (node (plist-get (gethash file mm-notes--index) :nodes))
      (when (and (<= (nth 2 node) pos)
                 (or (null best) (> (nth 2 node) (nth 2 best))))
        (setq best node)))
    best))

(defun mm-notes-backlinks-of (id)
  "Return (FILE POSITION SOURCE-NODE) for each link to ID."
  (let (result)
    (maphash (lambda (file entry)
               (dolist (link (plist-get entry :links))
                 (when (equal (car link) id)
                   (push (list file (cdr link) (mm-notes--node-at file (cdr link)))
                         result))))
             mm-notes--index)
    (nreverse result)))

(defun mm-notes--agenda-files ()
  "Indexed files that contain tasks or dates."
  (let (files)
    (maphash (lambda (file entry)
               (when (and (plist-get entry :agenda)
                          (not (string-match-p "archive" file)))
                 (push file files)))
             mm-notes--index)
    (sort files #'string<)))

;;; Commands

(defun mm-notes--slug (title)
  "Return a file name slug for TITLE: lower case, words joined by dashes."
  (let ((slug (downcase (replace-regexp-in-string "[^[:alnum:]]+" "-" title))))
    (string-trim slug "-+" "-+")))

(defun mm-notes-create (title)
  "Create a note titled TITLE, named like the desktop names new notes."
  (interactive "sTitle: ")
  (let* ((id (format-time-string mm-notes-id-format))
         (file (expand-file-name (concat id "--" (mm-notes--slug title) ".org")
                                 (mm-notes-directory))))
    (make-directory (file-name-directory file) t)
    (find-file file)
    (insert ":PROPERTIES:\n:ID:       " id "\n:END:\n#+title: " title "\n\n")
    (save-buffer)
    (when buffer-read-only (read-only-mode -1))
    file))

(defun mm-notes-visit (file &optional pos)
  "Open FILE at POS and show the entry there."
  (find-file file)
  (when pos
    (goto-char pos)
    (when (derived-mode-p 'org-mode)
      (org-fold-show-context 'link-search))
    (recenter 0)))

(defun mm-notes-find ()
  "Open a note by title, or create one when no title matches."
  (interactive)
  (mm-notes-update-index)
  (let* ((nodes (mm-notes-nodes))
         (dir (mm-notes-directory))
         (table (make-hash-table :test #'equal)))
    (dolist (node nodes)
      (let ((key (car node)))
        (when (gethash key table)
          (setq key (format "%s  (%s)" key
                            (file-relative-name (nth 2 node) dir))))
        (puthash key node table)))
    (let* ((choice (completing-read "Note: " table nil nil))
           (node (gethash choice table)))
      (if node
          (if (fboundp 'mm-library-open)
              (mm-library-open (nth 2 node) (nth 3 node))
            (mm-notes-visit (nth 2 node) (nth 3 node)))
        (when (y-or-n-p (format "Create note \"%s\"? " choice))
          (mm-notes-create choice))))))

(defun mm-notes--current-id ()
  "ID of the entry at point, or of the file."
  (or (org-entry-get nil "ID" t)
      (save-excursion
        (goto-char (point-min))
        (org-entry-get nil "ID"))))

(defun mm-notes-backlinks ()
  "List the notes that link to the entry at point."
  (interactive)
  (mm-notes-update-index)
  (let* ((id (or (mm-notes--current-id) (user-error "This entry has no ID")))
         (links (mm-notes-backlinks-of id))
         (buffer (get-buffer-create "*Backlinks*"))
         (dir (mm-notes-directory)))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (special-mode)
        (erase-buffer)
        (insert (propertize (format "%d %s to this note\n\n" (length links)
                                    (if (= 1 (length links)) "link" "links"))
                            'face 'bold))
        (dolist (link links)
          (pcase-let ((`(,file ,pos ,node) link))
            (insert-text-button (or (nth 1 node) (file-relative-name file dir))
                                'action (lambda (_) (mm-notes-visit file pos))
                                'follow-link t
                                'help-echo (file-relative-name file dir))
            (insert "\n  " (propertize (file-relative-name file dir) 'face 'shadow) "\n")))
        (goto-char (point-min))))
    (pop-to-buffer buffer)))

;;; Daily notes, capture, agenda, search

(defun mm-notes-daily-file (&optional time)
  "Daily note file for TIME (default today)."
  (expand-file-name (format-time-string "daily/%Y-%m-%d.org" time)
                    (mm-notes-directory)))

(defun mm-notes--ensure-daily (&optional time)
  "Create the daily note for TIME with the desktop's header if missing."
  (let ((file (mm-notes-daily-file time)))
    (unless (file-exists-p file)
      (make-directory (file-name-directory file) t)
      (with-temp-file file
        (insert (format-time-string "#+title:    %A, %d %b %Y" time) "\n"
                "#+category: daily\n\n")))
    file))

(defun mm-notes-today ()
  "Open today's daily note."
  (interactive)
  (find-file (mm-notes--ensure-daily)))

(defun mm-notes--capture-target ()
  "Visit today's daily note at its end, for `org-capture'."
  (set-buffer (find-file-noselect (mm-notes--ensure-daily)))
  (when buffer-read-only (read-only-mode -1))
  (widen)
  (goto-char (point-max)))

(setq org-capture-templates
      '(("n" "Note in today's daily" entry (function mm-notes--capture-target)
         "* %?\n%U\n" :empty-lines-before 1)
        ("t" "Task in today's daily" entry (function mm-notes--capture-target)
         "* TODO %?\n%U\n" :empty-lines-before 1)))

(defun mm-notes-capture ()
  "Write a quick note into today's daily note."
  (interactive)
  (org-capture nil "n"))

(defun mm-notes-agenda ()
  "Show this week's agenda."
  (interactive)
  (mm-notes-update-index)
  (org-agenda-list))

(defun mm-notes-tasks ()
  "List open tasks."
  (interactive)
  (mm-notes-update-index)
  (org-todo-list))

(defun mm-notes-search (query)
  "Search all notes for literal QUERY with ripgrep or Lisp."
  (interactive "sSearch notes: ")
  (when (string-empty-p query) (user-error "Enter some text to search for"))
  (mm-notes-update-index)
  (let* ((files (hash-table-keys mm-notes--index))
         (default-directory (or (car (mm-notes-roots)) default-directory))
         ;; Passing the indexed paths keeps rg's scope identical to Lisp,
         ;; including ignored scratch files, even across overlapping roots.
         (command (and files (mm-program-p "rg")
                       (concat "rg -inHF --no-heading -- "
                               (mapconcat #'shell-quote-argument
                                          (cons query files) " ")))))
    ;; Stay well below the shell's single-argument limit on large libraries.
    (if (and command (< (string-bytes command) 65536))
        (grep command)
      (mm-notes--lisp-search query default-directory))))

(defun mm-notes--lisp-search (query dir)
  "Search the indexed files for QUERY without external programs.
Show matches as `grep-mode' output relative to DIR."
  (let ((buffer (get-buffer-create "*notes search*"))
        (case-fold-search t)
        (count 0))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (format "Search for \"%s\" in %s\n\n" query dir))
        (dolist (file (sort (hash-table-keys mm-notes--index) #'string<))
          (with-temp-buffer
            (insert-file-contents file)
            (while (search-forward query nil t)
              (let ((line (line-number-at-pos))
                    (text (buffer-substring-no-properties
                           (line-beginning-position) (line-end-position))))
                (setq count (1+ count))
                (with-current-buffer buffer
                  (insert (format "%s:%d:%s\n" (file-relative-name file dir) line text))))
              (forward-line 1))))
        (insert (format "\n%d matches\n" count)))
      (setq default-directory dir)
      (grep-mode)
      (goto-char (point-min)))
    (pop-to-buffer buffer)))

;;; Startup and touch entry points

(mm-notes--apply-directory)
(mm-notes--load-index)

;; Scan once Emacs is idle, so startup stays fast.
(run-with-idle-timer 2 nil (lambda () (with-demoted-errors "Notes index: %S"
                                        (mm-notes-update-index))))

(defun mm-notes--directory-missing-p ()
  "Return non-nil when the notes directory does not exist yet."
  (not (file-directory-p (mm-notes-directory))))

(with-eval-after-load 'mm-home
  (mm-home-add "Notes" "Set folder" #'mm-notes-set-directory #'mm-notes--directory-missing-p)
  (mm-home-add "Notes" "Find note" #'mm-notes-find)
  (mm-home-add "Notes" "Today" #'mm-notes-today)
  (mm-home-add "Notes" "Capture" #'mm-notes-capture)
  (mm-home-add "Notes" "Agenda" #'mm-notes-agenda)
  (mm-home-add "Notes" "Tasks" #'mm-notes-tasks)
  (mm-home-add "Notes" "Search" #'mm-notes-search))

(provide 'mm-notes)
;;; mm-notes.el ends here
