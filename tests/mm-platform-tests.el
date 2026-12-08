;;; mm-platform-tests.el --- Tests for mm-platform -*- lexical-binding: t; -*-

;;; Code:

(require 'ert)
(require 'mm-platform)

(ert-deftest mm-program-p-finds-sh ()
  (should (mm-program-p "sh"))
  (should-not (mm-program-p "no-such-program-mobilemacs")))

(ert-deftest mm-termux-p-off-on-desktop ()
  (unless (mm-android-p)
    (should-not (mm-termux-p))))

(ert-deftest mm-storage-root-is-directory ()
  (should (file-directory-p mm-storage-root)))

(provide 'mm-platform-tests)
;;; mm-platform-tests.el ends here
