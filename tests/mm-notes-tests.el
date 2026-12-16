;;; mm-notes-tests.el --- Tests for mm-notes -*- lexical-binding: t; -*-

;;; Code:

(require 'ert)
(require 'mm-notes)

(defvar mm-test-root)

(defmacro mm-notes-test--with-notes (&rest body)
  "Run BODY with the fixture notes as the notes directory."
  `(let ((mm-notes-directory (expand-file-name "tests/fixtures/notes/" mm-test-root))
         (mm-notes-extra-directories nil)
         (mm-notes--index (make-hash-table :test #'equal))
         (mm-notes--index-file (make-temp-file "mm-index-"))
         (org-id-locations (make-hash-table :test #'equal)))
     (unwind-protect (progn (mm-notes-update-index) ,@body)
       (delete-file mm-notes--index-file))))

(ert-deftest mm-notes-index-finds-nodes ()
  (mm-notes-test--with-notes
   (let ((titles (mapcar #'car (mm-notes-nodes))))
     (should (member "Emacs on Android" titles))
     (should (member "2026-12-08" titles)))))

(ert-deftest mm-notes-index-registers-ids ()
  (mm-notes-test--with-notes
   (should (string-suffix-p "emacs-on-android.org"
                            (gethash "20261208T120000" org-id-locations)))))

(ert-deftest mm-notes-backlinks-found ()
  (mm-notes-test--with-notes
   (let ((links (mm-notes-backlinks-of "20261208T120000")))
     (should (= 1 (length links)))
     (should (string-suffix-p "daily/2026-12-08.org" (car (car links))))
     ;; The link sits under the "Daily note" heading, which has no ID, so
     ;; the source node is the file's own node.
     (should (equal (nth 1 (nth 2 (car links))) "2026-12-08")))))

(ert-deftest mm-notes-agenda-files-only-with-tasks ()
  (mm-notes-test--with-notes
   (should (equal (mapcar #'file-name-nondirectory org-agenda-files)
                  '("emacs-on-android.org")))))

(ert-deftest mm-notes-index-is-incremental ()
  (mm-notes-test--with-notes
   (should (= 0 (mm-notes-update-index)))))

(ert-deftest mm-notes-heading-cleanup ()
  (should (equal (mm-notes--clean-heading "TODO [#A] Read [[id:x][the paper]]  :work:")
                 "Read the paper")))

(ert-deftest mm-notes-scan-heading-with-id ()
  (with-temp-buffer
    (insert "#+title: T\n* TODO Task :x:\nSCHEDULED: <2026-01-01>\n:PROPERTIES:\n:CUSTOM: 1\n:ID:  abc\n:END:\nsee [[id:zzz][z]]\n")
    (let ((entry (mm-notes--scan-buffer "/tmp/t.org")))
      (should (equal (plist-get entry :nodes) '(("abc" "Task" 12))))
      (should (equal (car (car (plist-get entry :links))) "zzz"))
      (should (plist-get entry :agenda)))))

(ert-deftest mm-notes-create-uses-desktop-naming ()
  (let* ((dir (make-temp-file "mm-notes-" t))
         (mm-notes-directory dir)
         (file (mm-notes-create "My New Note!")))
    (unwind-protect
        (progn
          (should (string-match-p "/[0-9]\\{8\\}T[0-9]\\{6\\}--my-new-note\\.org\\'" file))
          (with-temp-buffer
            (insert-file-contents file)
            (should (string-match-p ":ID: +[0-9]\\{8\\}T[0-9]\\{6\\}" (buffer-string)))
            (should (string-match-p "#\\+title: My New Note!" (buffer-string)))))
      (kill-buffer (get-file-buffer file))
      (delete-directory dir t))))

(ert-deftest mm-notes-daily-file-format ()
  (let ((mm-notes-directory "/n/"))
    (should (equal (mm-notes-daily-file (encode-time '(0 0 0 9 12 2026 nil nil nil)))
                   "/n/daily/2026-12-09.org"))))

(ert-deftest mm-notes-lisp-search-finds-text ()
  (mm-notes-test--with-notes
   (mm-notes--lisp-search "swipe" (mm-notes-directory))
   (with-current-buffer "*notes search*"
     (should (string-match-p "emacs-on-android.org:[0-9]+:" (buffer-string)))
     (kill-buffer))))

(defmacro mm-notes-test--with-library (&rest body)
  "Run BODY with an extra Org repository and an isolated cache."
  (declare (indent 0))
  `(mm-notes-test--with-notes
    (let* ((repo (file-name-as-directory (make-temp-file "Quantum notes " t)))
           (note (expand-file-name "scratch/bacon-shor.org" repo))
           (mm-notes-extra-directories (list repo repo (expand-file-name "missing" repo))))
      (unwind-protect
          (progn
            (make-directory (file-name-directory note))
            (with-temp-file note
              (insert "#+title: Bacon–Shor\n* Gauge\n:PROPERTIES:\n:ID: gauge-1\n:END:\n"
                      "A parity [test] with [[id:20261208T120000]].\n"))
            ,@body)
        (delete-directory repo t)))))

(ert-deftest mm-notes-multiple-roots-and-plain-files ()
  (mm-notes-test--with-library
    (should (equal (mm-notes-roots) (list (mm-notes-directory) repo)))
    (should (mm-notes-file-p note))
    (should-not (mm-notes-file-p (expand-file-name "note.html" repo)))
    (let ((plain (expand-file-name "template.org" repo)))
      (with-temp-file plain (insert "* A plain heading\n"))
      (should (= 2 (mm-notes-update-index)))
      (let ((nodes (mm-notes-nodes)))
        (should (member (list "template" nil plain 1) nodes))
        (should (member (list "Bacon–Shor" nil note 1) nodes))
        (should (equal (cadr (assoc "Gauge" nodes)) "gauge-1"))
        (should (= 2 (length (mm-notes-backlinks-of "20261208T120000"))))
        (should (equal (gethash "gauge-1" org-id-locations) (abbreviate-file-name note)))
        (should-not (gethash nil org-id-locations))
        (should (= 0 (mm-notes-update-index)))
        (let ((mm-notes-extra-directories nil))
          (mm-notes-update-index)
          (mm-notes--load-index)
          (should-not (gethash "gauge-1" org-id-locations))
          (should-not (assoc "template" (mm-notes-nodes))))))))

(ert-deftest mm-notes-search-respects-extra-roots-and-exclusions ()
  (mm-notes-test--with-library
    (dolist (dir '("_extensions" "template_files" "_freeze" ".git" "org-attach"))
      (let ((file (expand-file-name (concat dir "/copy.org") repo)))
        (make-directory (file-name-directory file))
        (with-temp-file file (insert "parity [test]"))
        (should-not (mm-notes-file-p file))))
    (let ((mm-notes-directory (expand-file-name "absent" repo)))
      (cl-letf (((symbol-function 'mm-program-p) (lambda (_) nil)))
        (save-window-excursion
          (mm-notes-search "PARITY [test]")
          (with-current-buffer "*notes search*"
            (should (equal default-directory repo))
            (should (string-match-p "scratch/bacon-shor.org:6:" (buffer-string)))
            (should-not (string-match-p "copy.org" (buffer-string)))
            (kill-buffer))))
      (cl-letf (((symbol-function 'mm-program-p) (lambda (_) t))
                ((symbol-function 'grep) #'identity))
        (let ((command (mm-notes-search "parity [test]")))
          (should (string-search (shell-quote-argument note) command))
          (should-not (string-search "copy.org" command)))))))

(ert-deftest mm-notes-secondary-save-refreshes-title-and-ids ()
  (mm-notes-test--with-library
    (mm-notes-update-index)
    (with-temp-buffer
      (setq buffer-file-name note)
      (insert "#+title: Changed\n")
      (mm-notes--after-save))
    (should (assoc "Changed" (mm-notes-nodes)))
    (should-not (gethash "gauge-1" org-id-locations))))

(defmacro mm-notes-test--workspace (&rest body)
  "Run BODY in a new Notes folder with no enrolled repository."
  (declare (indent 0))
  `(save-window-excursion
     (let* ((dir (file-name-as-directory (make-temp-file "mobile notes " t)))
            (mm-notes-directory dir)
            (mm-notes-extra-directories nil)
            (mm-notes--index (make-hash-table :test #'equal))
            (mm-notes--index-file (expand-file-name ".index" dir))
            (org-agenda-files nil)
            (org-id-locations (make-hash-table :test #'equal)))
       (unwind-protect
           (progn ,@body)
         (dolist (buf (buffer-list))
           (when (or (equal (buffer-name buf) "*Notes*")
                     (and (buffer-file-name buf)
                          (string-prefix-p dir (buffer-file-name buf))))
             (with-current-buffer buf (set-buffer-modified-p nil))
             (kill-buffer buf)))
         (delete-directory dir t)))))

(ert-deftest mm-notes-panel-links-the-root-index-and-updates-sync-label ()
  (mm-notes-test--workspace
    (let ((home (expand-file-name "Home.org" dir))
          (mm-sync--root dir) (mm-sync--message "Ready") opened)
      (make-directory (expand-file-name ".git" dir))
      (with-temp-file home (insert "#+title: Home\n"))
      (mm-notes-panel)
      (setq mm-sync--message "Synced")
      (run-hooks 'mm-sync-status-change-hook)
      (should (string-search "Synced" (buffer-string)))
      (search-forward "Open index")
      (cl-letf (((symbol-function 'mm-library-open) (lambda (file) (setq opened file))))
        (push-button (1- (point))))
      (should (equal home opened)))))

(ert-deftest mm-notes-task-row-completes-and-saves ()
  (mm-notes-test--workspace
    (let ((saved nil))
      (let ((after-save-hook (cons (lambda () (push buffer-file-name saved))
                                   after-save-hook)))
        (mm-notes-panel)
        (should (eq mm-ui-tab 'notes))
        (should buffer-read-only)
        (mm-notes-add-task "Read a paper")
        (should (equal org-agenda-files (list (mm-notes-daily-file))))
        (search-forward "Read a paper")
        (push-button (1- (point)))
        (search-forward "Mark done")
        (push-button (1- (point)))
        (should-not org-agenda-files)
        (should (equal saved (make-list 2 (mm-notes-daily-file))))
        (with-temp-buffer
          (insert-file-contents (mm-notes-daily-file))
          (should (re-search-forward "^:ID: [0-9]+T[0-9]+" nil t))
          (should (search-forward "* DONE Read a paper" nil t)))))))

(ert-deftest mm-notes-capture-preserves-live-edits ()
  (mm-notes-test--workspace
    (mm-notes-today)
    (read-only-mode -1)
    (goto-char (point-max))
    (insert "Earlier draft")
    (cl-letf (((symbol-function 'yes-or-no-p) #'ignore))
      (should-error (mm-notes-capture "Declined") :type 'user-error)
      (should (buffer-modified-p)))
    (cl-letf (((symbol-function 'yes-or-no-p) #'always))
      (mm-notes-capture "New note"))
    (should-not (buffer-modified-p))
    (with-temp-buffer
      (insert-file-contents (mm-notes-daily-file))
      (should (search-forward "Earlier draft\n\n* New note" nil t))
      (should-not (string-match-p "Declined" (buffer-string))))))

(ert-deftest mm-notes-extra-repo-stays-out-of-tasks-and-primary-find ()
  (mm-notes-test--workspace
    (let* ((repo (expand-file-name "quantum-notes" dir))
           (mm-notes-extra-directories (list repo)))
      (make-directory repo)
      (with-temp-file (expand-file-name "lecture.org" repo)
        (insert "#+title: Lecture\n* TODO Extra task\n<2026-12-16 Wed>\n"))
      (mm-notes-panel)
      (should (assoc "Lecture" (mm-notes-nodes)))
      (should-not org-agenda-files)
      (should-not (string-match-p "Extra task" (buffer-string)))
      (cl-letf (((symbol-function 'completing-read)
                 (lambda (_ table &rest _)
                   (should-not (gethash "Lecture" table)) "")))
        (mm-notes-find-primary)))))

(ert-deftest mm-notes-sync-only-after-explicit-consent ()
  (mm-notes-test--workspace
    (let ((org-directory org-directory)
          (org-default-notes-file org-default-notes-file)
          (org-attach-id-dir org-attach-id-dir)
          enrolled consent)
      (cl-letf (((symbol-function 'customize-save-variable) #'set)
                ((symbol-function 'mm-sync-eligible-p) #'always)
                ((symbol-function 'mm-sync-enabled-p) #'ignore)
                ((symbol-function 'mm-sync-enable) (lambda (folder) (setq enrolled folder)))
                ((symbol-function 'yes-or-no-p) (lambda (_) consent)))
        (mm-notes-panel)
        (should-not enrolled)
        (mm-notes-set-directory dir)
        (should-not enrolled)
        (setq consent t)
        (mm-notes-set-directory dir)
        (should (equal enrolled dir))))))

(ert-deftest mm-notes-provider-paths-use-lisp ()
  (let ((mm-notes--index (make-hash-table :test #'equal)))
    (puthash "/content/storage/example.org" nil mm-notes--index)
    (cl-letf (((symbol-function 'mm-notes-update-index) #'ignore)
              ((symbol-function 'mm-program-p) #'always)
              ((symbol-function 'mm-notes--lisp-search) (lambda (query _) query))
              ((symbol-function 'grep) (lambda (&rest _) (ert-fail "Unexpected rg"))))
      (should (equal (mm-notes-search "literal") "literal")))))

(ert-deftest mm-notes-search-can-visit-matches ()
  (mm-notes-test--workspace
    (let* ((file (expand-file-name "a note.org" dir))
           (has-rg (executable-find "rg")))
      (with-temp-file file (insert "#+title: Note\nFind me here\n"))
      (dolist (rg (if has-rg '(nil t) '(nil)))
        (mm-notes-panel)
        (let ((result (cl-letf (((symbol-function 'mm-program-p) (lambda (_) rg)))
                        (mm-notes-search "find me"))))
          (unwind-protect
              (with-current-buffer result
                (when-let* ((proc (get-buffer-process result)))
                  (with-timeout (5 (ert-fail "Search stalled"))
                    (while (process-live-p proc) (accept-process-output proc 0.1))))
                (should (equal default-directory dir))
                (funcall next-error-function 1 t)
                (should (equal buffer-file-name file))
                (should (= 2 (line-number-at-pos))))
            (kill-buffer result)))))))

(provide 'mm-notes-tests)
;;; mm-notes-tests.el ends here
