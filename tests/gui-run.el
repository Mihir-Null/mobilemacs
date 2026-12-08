;;; gui-run.el --- Run the GUI tests inside a graphical Emacs -*- lexical-binding: t; -*-

;;; Commentary:

;; Usage: xvfb-run -a emacs -Q -l tests/gui-run.el
;; (or `make test-gui').  Loads Mobilemacs like tests/run.el, then runs
;; the tests in tests/gui/*.el, which need a real frame: touch gestures
;; are fed to touch-screen.el as if they came from a touchscreen.

;;; Code:

(require 'ert)

(defvar mm-test-root
  (file-name-directory
   (directory-file-name (file-name-directory (or load-file-name buffer-file-name)))))

(setq user-emacs-directory (expand-file-name ".test-home/" mm-test-root))
(setq package-user-dir (expand-file-name "elpa/" user-emacs-directory))
(setenv "MOBILEMACS_NO_INSTALL" "1")
(load (expand-file-name "early-init.el" mm-test-root) nil t)
(package-initialize)
(load (expand-file-name "init.el" mm-test-root) nil t)
(run-hooks 'after-init-hook 'emacs-startup-hook)

(dolist (file (directory-files (expand-file-name "tests/gui/" mm-test-root) t "\\.el\\'"))
  (load file nil t))

;; A GUI Emacs prints `message' output to *Messages*, not stdout, so
;; copy that buffer to a file the caller can read (MM_GUI_LOG).
(let* ((stats (ert-run-tests-batch t))
       (log (getenv "MM_GUI_LOG")))
  (when log
    (with-current-buffer "*Messages*"
      (write-region (point-min) (point-max) log)))
  (kill-emacs (if (zerop (ert-stats-completed-unexpected stats)) 0 1)))

;;; gui-run.el ends here
