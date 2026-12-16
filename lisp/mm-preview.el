;;; mm-preview.el --- Open rendered notes on Android -*- lexical-binding: t; -*-

;;; Commentary:
;; Keep one short-lived preview.  A browser needs HTTP to load JavaScript
;; modules and relative files.  A PDF viewer needs only a single document.

;;; Code:

(require 'browse-url)
(require 'mm-platform)

(defconst mm-preview--script
  (expand-file-name "../scripts/preview.py" (file-name-directory
                                            (or load-file-name buffer-file-name))))

(defvar mm-preview--server nil)
(defvar mm-preview--copy nil)

(defun mm-preview-stop ()
  "Stop the current HTML server and remove any temporary PDF."
  (interactive)
  (when (and mm-preview--server (process-live-p mm-preview--server))
    (delete-process mm-preview--server))
  (setq mm-preview--server nil)
  (when mm-preview--copy
    (ignore-errors (delete-file mm-preview--copy))
    (setq mm-preview--copy nil)))

(add-hook 'kill-emacs-hook #'mm-preview-stop)

(defun mm-preview--html (file)
  "Start a loopback server for FILE and open its URL when ready."
  (let ((python (or (executable-find "python3") (executable-find "python")
                    (user-error "Install Python in Termux with pkg install python")))
        (default-directory (file-name-directory mm-preview--script))
        (output ""))
    (setq mm-preview--server
          (make-process
           :name "mobilemacs-preview" :noquery t :connection-type 'pipe
           :command (list python "-I" mm-preview--script file)
           :filter
           (lambda (process chunk)
             (when (and (eq process mm-preview--server) output)
               (setq output (concat output chunk))
               (when (string-match "\\`\\(http://127\\.0\\.0\\.1:[0-9]+/[^\n]+\\)\n" output)
                 (let ((url (match-string 1 output)))
                   (setq output nil)
                   (condition-case err
                       (browse-url url)
                     (error
                      (mm-preview-stop)
                      (message "Cannot open preview: %s" (error-message-string err))))))))
           :sentinel
           (lambda (process _event)
             (when (and (eq process mm-preview--server) (eq (process-status process) 'exit))
               (setq mm-preview--server nil)
               (when output
                 (message "Preview failed: %s" (string-trim output)))))))))

(defun mm-preview-open (file)
  "Open the local HTML or PDF export FILE using the system viewer.
Only open trusted HTML.  Its JavaScript can load external resources."
  (interactive "fExport: ")
  (setq file (expand-file-name file))
  (unless (and (not (file-remote-p file))
               (not (string-prefix-p "/content/" file))
               (file-regular-p file) (file-readable-p file))
    (user-error "Preview needs a readable local file"))
  (pcase (downcase (or (file-name-extension file) ""))
    ((or "html" "htm")
     (mm-preview-stop)
     (mm-preview--html file))
    ("pdf"
     (mm-preview-stop)
     ;; Android grants the external app write access to the document.
     (when (mm-android-p)
       (setq mm-preview--copy (make-temp-file "mm-preview-" nil ".pdf"))
       (copy-file file mm-preview--copy t)
       (setq file mm-preview--copy))
     (browse-url-of-file file))
    (_ (user-error "Select an HTML or PDF export"))))

(provide 'mm-preview)
;;; mm-preview.el ends here
