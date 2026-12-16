;;; mm-sync-tests.el --- Notes sync scope and queue -*- lexical-binding: t; -*-

;;; Code:
(require 'ert)
(require 'mm-sync)

(defmacro mm-sync-test--isolated (&rest body)
  "Use a temporary directory for BODY, without starting a remote operation."
  (declare (indent 0))
  `(let* ((user-emacs-directory (file-name-as-directory (make-temp-file "sync-" t)))
          (mm-sync--enrollment (mm-var-file "enrolled"))
          (mm-notes-directory (expand-file-name "Notes" user-emacs-directory))
          (other (expand-file-name "Other" user-emacs-directory))
          (mm-notes-extra-directories (list other))
          (mm-sync--process nil) (mm-sync--timer nil) (mm-sync--root nil)
          (mm-sync--message "") (mm-sync--paused nil))
     (unwind-protect
         (progn
           (make-directory (expand-file-name ".git" mm-notes-directory) t)
           (make-directory other)
           (cl-letf (((symbol-function 'mm-sync--schedule) #'ignore))
             ,@body))
       (delete-directory user-emacs-directory t))))

(defun mm-sync-test--save (file text)
  "Simulate saving TEXT to FILE."
  (with-temp-file file (insert text))
  (with-temp-buffer
    (setq buffer-file-name file)
    (mm-sync--saved)))

(ert-deftest mm-sync-requires-explicit-primary-root ()
  (mm-sync-test--isolated
    (should-not (mm-sync-enabled-p))
    (should-error (mm-sync-enable other) :type 'user-error)
    (mm-sync-enable mm-notes-directory)
    (should (mm-sync-enabled-p))
    (should (equal mm-sync--root (mm-sync--read mm-sync--enrollment)))
    (let ((mm-notes-directory other))
      (should-not (mm-sync-enabled-p)))
    (mm-sync-disable)
    (should-not (mm-sync-enabled-p))
    (should-not (file-exists-p mm-sync--enrollment))))

(ert-deftest mm-sync-no-gitling ()
  (mm-sync-test--isolated
    (let ((mm-notes-directory (expand-file-name
                               "Android/media/com.maneeshacooray.gitling/Notes" other)))
      (make-directory (expand-file-name ".git" mm-notes-directory) t)
      (should-not (mm-sync-eligible-p mm-notes-directory)))))

(ert-deftest mm-sync-blocks-content-providers-before-probing ()
  (cl-letf (((symbol-function 'file-directory-p)
             (lambda (_) (ert-fail "Should not probe a content provider"))))
    (should-not (mm-sync-eligible-p "/content/storage/provider.example/Notes/"))
    (should-not (mm-sync-eligible-p "/content/other/Notes"))))

(ert-deftest mm-sync-forget-requires-confirmation-and-preserves-pin ()
  (mm-sync-test--isolated
    (mm-sync-enable mm-notes-directory)
    (let ((queue (mm-sync--file mm-sync--root ".eld"))
          (pin (mm-sync--file mm-sync--root ".json")))
      (mm-sync--write queue '(("deleted.org" "snapshot")))
      (mm-sync--write pin "original")
      (cl-letf (((symbol-function 'yes-or-no-p) #'ignore))
        (mm-sync-forget-pending)
        (should (mm-sync--read queue)))
      (cl-letf (((symbol-function 'yes-or-no-p) (lambda (_) t)))
        (let ((mm-sync--process t))
          (should-error (mm-sync-forget-pending) :type 'user-error))
        (mm-sync-forget-pending))
      (should-not (mm-sync--read queue))
      (should (equal (mm-sync--read pin) "original"))
      (should mm-sync--paused)
      (mm-sync-now)
      (should-not mm-sync--paused))))

(ert-deftest mm-sync-only-saved-org-notes-in-primary ()
  (mm-sync-test--isolated
    (let ((note (expand-file-name "new.org" mm-notes-directory)))
      (mm-sync-test--save note "Disabled")
      (mm-sync-enable mm-notes-directory)
      (let ((queue (mm-sync--file mm-sync--root ".eld")))
        (mm-sync-test--save (expand-file-name "other.org" other) "Private")
        (mm-sync-test--save (expand-file-name "other.txt" mm-notes-directory) "Text")
        (should-not (file-exists-p queue))
        (mm-sync-test--save note "First")
        (let ((sent (mm-sync--read queue)))
          (mm-sync-test--save note "Second")
          (should (equal (seq-difference (mm-sync--read queue) sent #'equal)
                         (list (list "new.org" (secure-hash 'sha256 "Second")))))
          (mm-sync-disable)
          (mm-sync-test--save note "Another")
          (should (equal (mm-sync--read queue)
                         (list (list "new.org" (secure-hash 'sha256 "Second"))))))))))

(provide 'mm-sync-tests)
;;; mm-sync-tests.el ends here
