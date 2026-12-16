;;; mm-read-tests.el --- Tests for mm-read -*- lexical-binding: t; -*-

;;; Code:

(require 'ert)
(require 'mm-read)
(require 'org)

(defvar mm-test-root)

(defun mm-read-test--fixture ()
  "Path of the Org fixture."
  (expand-file-name "tests/fixtures/notes/emacs-on-android.org" mm-test-root))

(ert-deftest mm-read-opens-files-read-only ()
  (let ((mm-read-first t))
    (with-current-buffer (find-file-noselect (mm-read-test--fixture))
      (unwind-protect
          (progn
            (should buffer-read-only)
            (should (equal (mm-read--button-label) "Edit"))
            (mm-read-toggle-edit)
            (should-not buffer-read-only)
            (should (equal (mm-read--button-label) "Done"))
            (mm-read-toggle-edit)
            (should buffer-read-only))
        (kill-buffer)))))

(ert-deftest mm-read-new-files-stay-editable ()
  (let ((mm-read-first t)
        (file (make-temp-file "mm-read-" nil ".txt")))
    (delete-file file)
    (with-current-buffer (find-file-noselect file)
      (unwind-protect (should-not buffer-read-only)
        (set-buffer-modified-p nil)
        (kill-buffer)))))

(ert-deftest mm-read-notes-scope ()
  (let ((mm-read-first 'notes)
        (org-directory (expand-file-name "tests/fixtures/notes/" mm-test-root)))
    (with-temp-buffer
      (setq buffer-file-name (mm-read-test--fixture))
      (should (mm-read--wanted-p))
      (setq buffer-file-name (expand-file-name "README.md" mm-test-root))
      (should-not (mm-read--wanted-p))
      (setq buffer-file-name nil))))

(ert-deftest mm-read-tap-on-heading-folds ()
  (with-current-buffer (find-file-noselect (mm-read-test--fixture))
    (unwind-protect
        (progn
          (set-window-buffer (selected-window) (current-buffer))
          (goto-char (point-min))
          (re-search-forward "^\\* Gestures")
          (beginning-of-line)
          (let ((event `(mouse-1 ,(posn-at-point (point)))))
            (cl-letf (((symbol-function 'posn-point) (lambda (_) (point)))
                      ((symbol-function 'posn-window) (lambda (_) (selected-window))))
              (mm-read-org-tap event)))
          (end-of-line)
          (should (invisible-p (point))))
      (kill-buffer))))

(ert-deftest mm-read-hides-file-drawer-only-while-reading ()
  (let ((mm-read-first t))
    (with-current-buffer (find-file-noselect (mm-read-test--fixture))
      (unwind-protect
          (progn
            (goto-char (point-min))
            (should (invisible-p (point)))
            (mm-read-toggle-edit)
            (should-not (invisible-p (point)))
            (mm-read-toggle-edit)
            (should (invisible-p (point))))
        (kill-buffer)))))

(ert-deftest mm-read-drawer-scan-stops-at-end-of-buffer ()
  (with-temp-buffer
    (insert "#+title: x\n\n")
    (mm-read--hide-file-drawer)
    (should t)))

(ert-deftest mm-read-typst-is-source-only-during-edits ()
  (let* ((mm-typst-enabled nil)
         (text "#+title: Parity\n#+quarto_options: format:html\n#+begin_src typst\n$ X $\n#+end_src\n")
         (file (make-temp-file "mm-read-" nil ".org" text)))
    (with-current-buffer (find-file-noselect file)
      (unwind-protect
          (progn
            (goto-char (point-min))
            (forward-line 1)
            (should (invisible-p (point)))
            (should (= 1 (length mm-typst--overlays)))
            (mm-read-toggle-edit)
            (should-not mm-typst--overlays)
            (should-not (invisible-p (point)))
            (mm-read-toggle-edit)
            (should (= 1 (length mm-typst--overlays)))
            (should (equal (buffer-string) text))
            (should-not (buffer-modified-p)))
        (kill-buffer)
        (delete-file file)))))

(provide 'mm-read-tests)
;;; mm-read-tests.el ends here
