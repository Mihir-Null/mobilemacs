;;; mm-preview-tests.el --- Preview handoff checks -*- lexical-binding: t; -*-

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'mm-preview)

(ert-deftest mm-preview-pdf-on-android-is-a-temporary-copy ()
  (let ((pdf (make-temp-file "note" nil ".pdf" "sample"))
        mm-preview--copy mm-preview--server opened)
    (unwind-protect
        (cl-letf (((symbol-function 'mm-android-p) (lambda () t))
                  ((symbol-function 'browse-url-of-file)
                   (lambda (file) (setq opened file))))
          (mm-preview-open pdf)
          (should (file-equal-p opened mm-preview--copy))
          (should-not (file-equal-p pdf opened))
          (should (equal "sample" (with-temp-buffer
                                    (insert-file-contents opened)
                                    (buffer-string))))
          (mm-preview-stop)
          (should (file-exists-p pdf))
          (should-not (file-exists-p opened)))
      (delete-file pdf)
      (mm-preview-stop))))

(ert-deftest mm-preview-html-waits-for-loopback-url ()
  (let ((file (make-temp-file "test export " nil ".html"))
        mm-preview--copy mm-preview--server opened filter args)
    (unwind-protect
        (cl-letf (((symbol-function 'make-process)
                   (lambda (&rest keys)
                     (setq args (plist-get keys :command)
                           filter (plist-get keys :filter))
                     'fake))
                  ((symbol-function 'executable-find) (lambda (_name) "/bin/python3"))
                  ((symbol-function 'browse-url) (lambda (url) (setq opened url))))
          (mm-preview-open file)
          (should (equal args (list "/bin/python3" "-I" mm-preview--script file)))
          (should (file-readable-p mm-preview--script))
          (funcall filter 'fake "http://127.0.0.1:5000/token/")
          (should-not opened)
          (funcall filter 'fake "note%20one.html\n")
          (should (equal opened "http://127.0.0.1:5000/token/note%20one.html")))
      (delete-file file))))

(provide 'mm-preview-tests)
;;; mm-preview-tests.el ends here
