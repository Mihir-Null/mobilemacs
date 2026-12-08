;;; run.el --- Load Mobilemacs in batch and run its ERT tests -*- lexical-binding: t; -*-

;;; Commentary:

;; Usage: emacs --batch -l tests/run.el
;;
;; Uses .test-home/ as `user-emacs-directory', so packages installed for
;; the tests stay out of your real ~/.emacs.d.  Set
;; MOBILEMACS_NO_INSTALL=1 to run without network.

;;; Code:

(require 'ert)

(defvar mm-test-root
  (file-name-directory
   (directory-file-name (file-name-directory (or load-file-name buffer-file-name)))))

(setq user-emacs-directory (expand-file-name ".test-home/" mm-test-root))
(make-directory user-emacs-directory t)
(setq package-user-dir (expand-file-name "elpa/" user-emacs-directory))

(load (expand-file-name "early-init.el" mm-test-root) nil t)
(package-initialize)
(load (expand-file-name "init.el" mm-test-root) nil t)
(run-hooks 'after-init-hook 'emacs-startup-hook)

(dolist (file (directory-files (expand-file-name "tests/" mm-test-root) t "-tests\\.el\\'"))
  (load file nil t))

(ert-run-tests-batch-and-exit (car command-line-args-left))

;;; run.el ends here
