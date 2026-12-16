;;; mm-typst-tests.el --- Tests for inline Typst previews -*- lexical-binding: t; -*-

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'mm-typst)

(ert-deftest mm-typst-previews-leave-source-intact ()
  (with-temp-buffer
    (insert "#+begin_src typst\n$ x^2 $\n#+end_src\n"
            "#+begin_src python\nprint(1)\n#+end_src\n")
    (org-mode)
    (set-buffer-modified-p nil)
    (let ((text (buffer-string)) (mm-typst-enabled nil))
      (mm-typst-show)
      (should-not mm-typst--overlays)
      (read-only-mode 1)
      (mm-typst-show)
      (mm-typst-show)
      (should (= 1 (length mm-typst--overlays)))
      (let ((ov (car mm-typst--overlays)))
        (should (string-match-p "disabled" (overlay-get ov 'display)))
        (should (equal (buffer-substring-no-properties (overlay-start ov) (overlay-end ov))
                       "#+begin_src typst\n$ x^2 $\n#+end_src"))
        (mm-typst-clear)
        (should-not (overlay-buffer ov)))
      (should (equal text (buffer-string)))
      (should-not (buffer-modified-p)))))

(ert-deftest mm-typst-rejects-external-code ()
  (with-temp-buffer
    (insert "#+begin_src typst\n#import \"@preview/pkg:1.0.0\"\n#+end_src\n")
    (org-mode)
    (read-only-mode 1)
    (let ((mm-typst-enabled t))
      (cl-letf (((symbol-function 'display-images-p) #'always)
                ((symbol-function 'image-type-available-p) #'always)
                ((symbol-function 'executable-find) #'always))
        (mm-typst-show)
        (should (string-match-p "External code"
                                (overlay-get (car mm-typst--overlays) 'display)))))))

(ert-deftest mm-typst-compiles-serially-and-reports-errors ()
  (skip-unless (executable-find "typst"))
  (with-temp-buffer
    (insert "#+begin_src typst\n$ X times.circle X $\n#+end_src\n"
            "#+begin_src typst\n$ Phi^+ $\n#+end_src\n")
    (org-mode)
    (read-only-mode 1)
    (let ((mm-typst-enabled t))
      (cl-letf (((symbol-function 'display-images-p) #'always)
                ((symbol-function 'image-type-available-p) #'always)
                ((symbol-function 'create-image)
                 (lambda (data &rest _) (and (string-prefix-p "\x89PNG" data) 'png))))
        (mm-typst-show)
        (should mm-typst--process)
        (should mm-typst--queue)
        (mm-typst-clear)
        (should-not mm-typst--queue)
        (mm-typst-show)
        (with-timeout (15 (ert-fail "Typst queue stalled"))
          (while mm-typst--process (accept-process-output nil 0.05)))
        (should (eq 'png (overlay-get (car mm-typst--overlays) 'display)))
        (should (string-match-p "unknown symbol modifier"
                                (overlay-get (cadr mm-typst--overlays) 'display)))))))

(provide 'mm-typst-tests)
;;; mm-typst-tests.el ends here
