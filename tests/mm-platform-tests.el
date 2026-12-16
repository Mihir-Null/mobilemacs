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

(ert-deftest mm-termux-zsh-is-interactive-only ()
  (let ((system-type 'android)
        (mm-termux-bin "/test/usr/bin")
        (exec-path '("/test/usr/bin"))
        (shell-file-name "/system/bin/sh")
        (explicit-shell-file-name nil)
        (original (getenv "HOME")))
    (cl-letf (((symbol-function 'file-executable-p) (lambda (_) t))
              ((symbol-function 'ansi-term)
               (lambda (shell _)
                 (should (equal shell "/test/usr/bin/zsh"))
                 (should (equal (getenv "HOME") "/data/data/com.termux/files/home")))))
      (mm-termux--shells)
      (should (equal shell-file-name "/test/usr/bin/bash"))
      (mm-termux-shell)
      (should (equal original (getenv "HOME"))))))

(provide 'mm-platform-tests)
;;; mm-platform-tests.el ends here
