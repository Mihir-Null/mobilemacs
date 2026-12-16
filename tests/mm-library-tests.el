;;; mm-library-tests.el --- Read a collection and open its exports -*- lexical-binding: t; -*-

(require 'ert)
(require 'mm-library)

(defmacro mm-test-collection (&rest body)
  "Run BODY with a small local Quarto project."
  (declare (indent 0))
  `(let* ((mm-notes-directory (file-name-as-directory (make-temp-file "mm-lib" t)))
          (mm-notes-extra-directories nil)
          (mm-notes--index-file (expand-file-name "index" mm-notes-directory))
          (mm-notes--index (make-hash-table :test #'equal))
          (org-agenda-files nil)
          (source (expand-file-name "demo.org" mm-notes-directory))
          (html (expand-file-name "demo.html" mm-notes-directory))
          (pdf (expand-file-name "demo.pdf" mm-notes-directory))
          (figure (expand-file-name "assets/demo.html" mm-notes-directory))
          opened)
     (save-window-excursion
       (unwind-protect
           (cl-letf (((symbol-function 'mm-preview-open)
                      (lambda (file) (setq opened (expand-file-name file)))))
             (make-directory (file-name-directory figure))
             (with-temp-file source
               (insert "#+title: Sample\n* A heading\n[[file:assets/demo.html][Figure]]\n"))
             (write-region "figure" nil figure nil 'silent)
             ,@body)
         (when-let* ((buffer (get-file-buffer source))) (kill-buffer buffer))
         (when (get-buffer "*Library*") (kill-buffer "*Library*"))
         (delete-directory mm-notes-directory t)))))

(ert-deftest mm-library-launches-export-with-note-ready-for-editing ()
  (mm-test-collection
    (write-region "html" nil html nil 'silent)
    (write-region "pdf" nil pdf nil 'silent)
    (mm-library)
    (goto-char (point-min))
    (search-forward "Sample")
    (button-activate (button-at (1- (point))))
    (should (equal opened html))
    (should buffer-read-only)
    (should (equal buffer-file-name source))
    (should (string-match-p "HTML.*PDF.*Run" header-line-format))
    (setq opened nil)
    (mm-library-open source 17)
    (should-not opened)
    (delete-file html)
    (mm-library-open source)
    (should (equal opened pdf))))

(ert-deftest mm-library-figure-is-an-explicit-link-not-a-note-export ()
  (mm-test-collection
    (mm-library-open source)
    (should-not opened)
    (goto-char (point-min))
    (search-forward "Figure")
    (org-open-at-point)
    (should (equal opened figure))))

(ert-deftest mm-library-header-tap-invokes-the-right-export ()
  (mm-test-collection
    (write-region "pdf" nil pdf nil 'silent)
    (find-file source)
    (let* ((pos (string-match "PDF" header-line-format))
           (map (get-text-property pos 'local-map header-line-format)))
      (should (lookup-key map [header-line mouse-2]))
      (funcall (lookup-key map [header-line mouse-1])
               (list 'mouse-1 (list (selected-window) 'header-line '(5 . 5) 1))))
    (should (equal opened pdf))))

(ert-deftest mm-library-supports-quarto-site-output ()
  (mm-test-collection
    (let ((site (expand-file-name "_site/demo.html" mm-notes-directory)))
      (make-directory (file-name-directory site))
      (write-region "test" nil site nil 'silent)
      (should (equal (mm-library--exports source) (list site))))))

(provide 'mm-library-tests)
;;; mm-library-tests.el ends here
