;;; mm-notes-tests.el --- Tests for mm-notes -*- lexical-binding: t; -*-

;;; Code:

(require 'ert)
(require 'mm-notes)

(defvar mm-test-root)

(defmacro mm-notes-test--with-notes (&rest body)
  "Run BODY with the fixture notes as the notes directory."
  `(let ((mm-notes-directory (expand-file-name "tests/fixtures/notes/" mm-test-root))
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

(provide 'mm-notes-tests)
;;; mm-notes-tests.el ends here
