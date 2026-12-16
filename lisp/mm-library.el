;;; mm-library.el --- A reading shelf for Org notes and their exports -*- lexical-binding: t; -*-

;;; Code:

(require 'mm-home)
(require 'mm-notes)
(require 'mm-preview)
(require 'mm-run)

(declare-function mm-agent-explain "mm-agent")
(declare-function mm-agent-pair "mm-agent")

(defun mm-library--exports (file)
  "Find same-stem exports for FILE, in HTML then PDF order.
Check adjacent exports and Quarto's _site tree.  Never guess that a
linked illustration in assets/ is the complete note."
  (when (and file (not (file-remote-p file)))
    (let* ((root (seq-find (lambda (dir) (file-in-directory-p file dir))
                           (mm-notes-roots)))
           (stem (file-name-sans-extension file))
           (site (and root (expand-file-name (file-relative-name stem root)
                                             (expand-file-name "_site/" root)))))
      (delq nil
            (mapcar (lambda (suffix)
                      (seq-find (lambda (path) (and path (file-regular-p path)
                                                   (file-readable-p path)))
                                (list (concat stem suffix)
                                      (and site (concat site suffix)))))
                    '(".html" ".pdf"))))))

(defun mm-library--show (file)
  "Show FILE and warn if its source appears to have changed."
  (let ((stale (and buffer-file-name
                    (or (buffer-modified-p)
                        (file-newer-than-file-p buffer-file-name file)))))
    (mm-preview-open file)
    (when stale
      (message "Saved export may predate this note.  Re-render in Helheim to update it."))))

(defun mm-library-open (file &optional pos)
  "Read FILE, keeping the note ready underneath its export.
When POS names a heading, go directly there instead of losing the target."
  (interactive "fRead note: ")
  (setq file (expand-file-name file))
  (if (member (downcase (or (file-name-extension file) "")) '("html" "htm" "pdf"))
      (mm-preview-open file)
    (mm-notes-visit file pos)
    (when (and (derived-mode-p 'org-mode) (or (null pos) (= pos 1))
               buffer-read-only (not (buffer-modified-p)))
      (when-let* ((exports (mm-library--exports file)))
        (let ((preferred (if (or (executable-find "python3") (executable-find "python"))
                             (car exports)
                           (or (seq-find (lambda (f) (string-suffix-p ".pdf" f)) exports)
                               (car exports)))))
          (with-demoted-errors "Reading inline instead: %s"
            (mm-library--show preferred)))))))

(defun mm-library--org-link (file _link)
  "Open a linked PDF or HTML FILE with its companion assets."
  (mm-preview-open file))

(defun mm-library--button (label action)
  "Make a thumb-sized header LABEL for ACTION."
  (let ((map (make-sparse-keymap)))
    (dolist (event '([header-line mouse-1] [header-line mouse-2]))
      (define-key map event
                  (lambda (click)
                    (interactive "e")
                    (select-window (posn-window (event-start click)))
                    (call-interactively action))))
    (propertize (concat " " label " ")
                'face '(:inherit link :weight semi-bold :underline nil :height 1.05)
                'mouse-face 'highlight 'local-map map)))

(defun mm-library--actions ()
  "Offer actions on the note or script currently being read."
  (when (and buffer-file-name
             (derived-mode-p 'org-mode 'prog-mode 'text-mode))
    (let ((org (derived-mode-p 'org-mode)))
      (when org
        (setq-local org-file-apps (copy-sequence org-file-apps))
        (add-to-list 'org-file-apps
                     '("\\.\\(?:html?\\|pdf\\)\\'" . mm-library--org-link)))
      (setq-local
       header-line-format
       (concat
        (propertize " " 'display '(space :height 1.65 :width 0.35))
        (when org
          (mapconcat
           (lambda (file)
             (mm-library--button (upcase (file-name-extension file))
                                 (lambda () (interactive) (mm-library--show file))))
           (mm-library--exports buffer-file-name) ""))
        (when (or org (derived-mode-p 'python-mode 'python-ts-mode 'sh-mode 'bash-ts-mode))
          (mm-library--button "Run" #'mm-run))
        (when (fboundp 'mm-agent-explain) (mm-library--button "Explain" #'mm-agent-explain))
        (when (fboundp 'mm-agent-pair) (mm-library--button "Pair" #'mm-agent-pair))))
      (when (and org (mm-notes-file-p buffer-file-name)
                 (save-excursion (goto-char (point-min))
                                 (re-search-forward "^[ \t]*:ID:[ \t]+" nil t)))
        (mm-mode-line-add-button "Links" #'mm-notes-backlinks "Show backlinks")))))

(add-hook 'find-file-hook #'mm-library--actions 85)

(defun mm-library--row (file title root)
  "Insert one tappable note with TITLE and a path relative to ROOT."
  (let* ((exports (mm-library--exports file))
         (label (if exports (upcase (file-name-extension (car exports))) "Org")))
    (insert-text-button
     (concat (propertize "  " 'face 'default)
             (propertize title 'face 'mm-home-heading)
             (propertize "\n  " 'face 'default)
             (propertize (concat label "   ") 'face 'success)
             (propertize (file-relative-name file root) 'face 'shadow))
     'mouse-face 'highlight 'follow-link t
     'help-echo "Open the latest saved export or read inline"
     'action (lambda (_) (mm-library-open file)))
    (insert "\n\n")))

(define-derived-mode mm-library-mode special-mode "Library"
  "Browse notes by collection without opening the keyboard."
  (setq-local cursor-type nil line-spacing 0.18)
  (visual-line-mode 1))

(defun mm-library ()
  "Refresh the note index and open a tappable reading list."
  (interactive)
  (mm-notes-update-index)
  (switch-to-buffer (get-buffer-create "*Library*"))
  (mm-library-mode)
  (setq default-directory (or (car (mm-notes-roots)) (mm-termux-home) default-directory))
  (let ((inhibit-read-only t) rows)
    (erase-buffer)
    (insert "\n " (propertize "Library" 'face 'mm-home-title) "\n\n")
    (mm-home--insert-grid '(("Find note" mm-notes-find) ("Search" mm-notes-search)
                            ("Open export" mm-preview-open) ("Refresh" mm-library)))
    (maphash (lambda (file entry)
               (push (cons file (plist-get entry :title)) rows))
             mm-notes--index)
    (setq rows (sort rows (lambda (a b) (string-lessp (downcase (cdr a))
                                                     (downcase (cdr b))))))
    (if (null rows)
        (progn
          (insert "\n  Choose a directory containing Org files.\n\n")
          (mm-home--insert-grid '(("Set folder" mm-notes-set-directory))))
      (dolist (root (mm-notes-roots))
        (let ((collection (seq-filter (lambda (row) (string-prefix-p root (car row))) rows)))
          (when collection
            (insert "\n " (propertize (file-name-nondirectory (directory-file-name root))
                                      'face 'mm-home-heading)
                    (propertize (format "   %s\n\n" (length collection)) 'face 'shadow))
            (dolist (row collection)
              (mm-library--row (car row) (cdr row) root))
            (setq rows (seq-difference rows collection))))))
    (goto-char (point-min))))

(defun mm-library-stop-preview ()
  "Close the local preview server or temporary PDF."
  (interactive)
  (mm-preview-stop)
  (when (derived-mode-p 'mm-home-mode) (mm-home-refresh))
  (message "Preview closed"))

(mm-home-add "Read" "Library" #'mm-library)
(mm-home-add "Read" "Find note" #'mm-notes-find)
(mm-home-add "Read" "Search" #'mm-notes-search)
(mm-home-add "Read" "Stop server" #'mm-library-stop-preview
             (lambda () (or mm-preview--server mm-preview--copy)))
(mm-home-add "Start" "Terminal" #'mm-termux-shell #'mm-termux-home)

(provide 'mm-library)
;;; mm-library.el ends here
