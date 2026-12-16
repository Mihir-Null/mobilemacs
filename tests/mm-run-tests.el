;;; mm-run-tests.el --- Local execution tests -*- lexical-binding: t; -*-
(require 'ert)
(require 'mm-run)

(ert-deftest mm-run-decline-starts-nothing ()
  (with-temp-buffer
    (org-mode)
    (insert "#+begin_src bash\necho do-not-run\n#+end_src\n")
    (goto-char (point-min))
    (cl-letf (((symbol-function 'yes-or-no-p) (lambda (&rest _) nil))
              ((symbol-function 'make-process) (lambda (&rest _) (ert-fail "ran"))))
      (mm-run))))

(ert-deftest mm-run-quarto-only-cell ()
  (with-temp-buffer
    (org-mode)
    (insert "#+begin_src python\nojs_define(x=1)\n#+end_src\n")
    (goto-char (point-min))
    (should-error (mm-run--source) :type 'user-error)))

(ert-deftest mm-run-output-is-separate ()
  (dolist (case '(("python" "print(6*7)") ("sh" "echo 42")))
    (skip-unless (executable-find "python3"))
    (save-window-excursion
      (with-temp-buffer
        (org-mode)
        (insert (format "#+begin_src %s\n  %s\n#+end_src\n" (car case) (cadr case)))
        (goto-char (point-min))
        (forward-line)
        (set-buffer-modified-p nil)
        (read-only-mode 1)
        (let ((note (current-buffer)))
          (cl-letf (((symbol-function 'yes-or-no-p) (lambda (&rest _) t)))
            (mm-run))
          (should-not (buffer-modified-p note))
          (with-current-buffer "*Mobilemacs output*"
            (unwind-protect
                (progn
                  (with-timeout (4 (ert-fail "process timed out"))
                    (while (get-buffer-process (current-buffer))
                      (accept-process-output nil 0.1)))
                  (should (string-match-p "^42$" (buffer-string))))
              (kill-buffer))))))))
;;; mm-run-tests.el ends here
