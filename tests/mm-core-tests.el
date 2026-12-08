;;; mm-core-tests.el --- Tests for startup and mm-core -*- lexical-binding: t; -*-

;;; Code:

(require 'ert)

(ert-deftest mm-all-modules-load ()
  "Every module in `mm-modules' loads without error."
  (should (null mm-load-errors))
  (dolist (m mm-modules)
    (should (featurep m))))

(ert-deftest mm-android-p-follows-system-type ()
  (let ((system-type 'android)) (should (mm-android-p)))
  (let ((system-type 'gnu/linux)) (should-not (mm-android-p))))

(ert-deftest mm-var-file-is-inside-user-dir ()
  (should (string-prefix-p (expand-file-name user-emacs-directory)
                           (mm-var-file "x"))))

(provide 'mm-core-tests)
;;; mm-core-tests.el ends here
