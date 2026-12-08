;;; mm-sidebar-tests.el --- Tests for mm-sidebar -*- lexical-binding: t; -*-

;;; Code:

(require 'ert)
(require 'mm-sidebar)

(defvar mm-test-root)

(defmacro mm-sidebar-test--with-frame (&rest body)
  "Run BODY with one window and the drawer closed afterwards."
  `(save-window-excursion
     (delete-other-windows)
     (setq mm-sidebar-project-root nil)
     (unwind-protect (progn ,@body)
       (setq mm-sidebar-project-root t)
       (mm-sidebar-close))))

(ert-deftest mm-sidebar-opens-and-closes ()
  (mm-sidebar-test--with-frame
   (let ((default-directory (expand-file-name "tests/fixtures/notes/" mm-test-root)))
     (mm-sidebar-toggle)
     (should (mm-sidebar-window))
     (should (eq (selected-window) (mm-sidebar-window)))
     (with-current-buffer (window-buffer (mm-sidebar-window))
       (should (derived-mode-p 'dired-mode))
       (should mm-sidebar-files-mode))
     (mm-sidebar-toggle)
     (should-not (mm-sidebar-window)))))

(ert-deftest mm-sidebar-opens-file-in-main-window ()
  (mm-sidebar-test--with-frame
   (let ((default-directory (expand-file-name "tests/fixtures/notes/" mm-test-root))
         (mm-sidebar-wide-columns 10000))
     (mm-sidebar-toggle)
     (with-current-buffer (window-buffer (mm-sidebar-window))
       (goto-char (point-min))
       (should (search-forward "emacs-on-android.org" nil t))
       (mm-sidebar-open))
     (with-current-buffer (window-buffer (selected-window))
       (should (equal (file-name-nondirectory (buffer-file-name))
                      "emacs-on-android.org"))
       ;; Narrow screen: the drawer closed itself.
       (should-not (mm-sidebar-window))
       (kill-buffer)))))

(ert-deftest mm-sidebar-enters-directory-and-goes-up ()
  (mm-sidebar-test--with-frame
   (let ((default-directory (expand-file-name "tests/fixtures/notes/" mm-test-root)))
     (mm-sidebar-toggle)
     (with-current-buffer (window-buffer (mm-sidebar-window))
       (goto-char (point-min))
       (should (re-search-forward " daily$" nil t))
       (mm-sidebar-open))
     (should (string-suffix-p "daily/" mm-sidebar--directory))
     (mm-sidebar-up)
     (should (string-suffix-p "notes/" mm-sidebar--directory)))))

(ert-deftest mm-sidebar-buffers-view-lists-files ()
  (mm-sidebar-test--with-frame
   (let ((mm-sidebar--view 'buffers))
     (with-current-buffer (mm-sidebar--buffers-buffer)
       (should (string-match-p "\\*Mobilemacs\\*\\|scratch" (buffer-string)))))))

(provide 'mm-sidebar-tests)
;;; mm-sidebar-tests.el ends here
