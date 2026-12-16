;;; mm-sync.el --- Opt-in Notes synchronization -*- lexical-binding: t; -*-

;;; Commentary:
;; Queue only files saved in the enrolled root.  Commit and fast-forward
;; rules live in notes-sync.py.  Keep the queue outside the repository.

;;; Code:
(require 'mm-notes)
(require 'json)
(defvar mm-root)
(declare-function mm-review-busy-p "mm-review" (root))

(defun mm-sync--read (file)
  "Read saved state from FILE."
  (when (file-readable-p file)
    (with-temp-buffer
      (insert-file-contents file)
      (read (current-buffer)))))

(defun mm-sync--write (file value)
  "Atomically persist VALUE in FILE."
  (let ((tmp (make-nearby-temp-file file))
        (print-length nil) (print-level nil))
    (unwind-protect
        (progn
          (with-temp-file tmp (prin1 value (current-buffer)))
          (rename-file tmp file t))
      (when (file-exists-p tmp) (delete-file tmp)))))

(defvar mm-sync--enrollment (mm-var-file "sync-root.eld"))
(defvar mm-sync--root (mm-sync--read mm-sync--enrollment))
(defvar mm-sync--process nil)
(defvar mm-sync--timer nil)
(defvar mm-sync--paused nil)
(defvar mm-sync--message "Ready")
(defvar mm-sync-status-change-hook nil
  "Hook for updating the visible status without changing windows.")

(defun mm-sync--file (root suffix)
  "Private state for ROOT with SUFFIX."
  (mm-var-file (concat "sync-" (secure-hash 'sha256 root) suffix)))

(defun mm-sync--provider-p (directory)
  "Check for Android document providers and Gitling-managed storage."
  (let ((path (file-name-as-directory (expand-file-name directory))))
    (or (string-prefix-p "/content/" path)
        (string-match-p "/com\\.maneeshacooray\\.gitling\\(?:\\.documents\\)?/" path))))

(defun mm-sync-eligible-p (directory)
  "Whether DIRECTORY is a primary local checkout outside shared providers."
  (and directory (not (file-remote-p directory))
       (not (mm-sync--provider-p directory))
       (file-directory-p directory)
       (file-equal-p directory (mm-notes-directory))
       (not (mm-sync--provider-p (file-truename directory)))
       (file-exists-p (expand-file-name ".git" directory))))

(defun mm-sync-enabled-p ()
  "Whether the current primary directory has been explicitly enrolled."
  (and mm-sync--root (mm-sync-eligible-p mm-sync--root)))

(defun mm-sync-busy-p (root)
  "Return non-nil while the sync helper runs in ROOT."
  (and mm-sync--process (file-equal-p root (process-get mm-sync--process 'root))))

(defun mm-sync-status ()
  "Short status for the Notes menu."
  (cond (mm-sync--process "Syncing...")
        ((mm-sync-enabled-p) mm-sync--message)
        (t "Sync off")))

(defun mm-sync--schedule (&optional delay)
  "Debounce sync by DELAY seconds unless a conflict requires review."
  (when (and (mm-sync-enabled-p) (not mm-sync--paused))
    (when mm-sync--timer (cancel-timer mm-sync--timer))
    (setq mm-sync--timer (run-at-time (or delay 4) nil #'mm-sync--start))))

(defun mm-sync--saved ()
  "Record the exact contents saved in the enrolled Notes folder."
  (when (and buffer-file-name (string-suffix-p ".org" buffer-file-name)
             (mm-sync-enabled-p) (mm-notes-file-p buffer-file-name)
             (not (file-symlink-p buffer-file-name))
             (mm-notes--primary-p buffer-file-name))
    (let* ((file (mm-sync--file mm-sync--root ".eld"))
           (pending (mm-sync--read file))
           (path (file-relative-name buffer-file-name mm-sync--root)))
      (setf (alist-get path pending nil nil #'equal)
            (list (with-temp-buffer
                    (set-buffer-multibyte nil)
                    (insert-file-contents-literally (expand-file-name path mm-sync--root))
                    (secure-hash 'sha256 (current-buffer)))))
      (mm-sync--write file pending)
      (unless mm-sync--paused (setq mm-sync--message "Saved locally"))
      (mm-sync--schedule)
      (run-hooks 'mm-sync-status-change-hook))))

(defun mm-sync--finish (proc _event)
  "Acknowledge successful saves from PROC, preserving concurrent edits."
  (when (memq (process-status proc) '(exit signal))
    (let* ((root (process-get proc 'root))
           (file (mm-sync--file root ".eld"))
           (code (process-exit-status proc))
           (output (with-current-buffer (process-buffer proc)
                     (string-trim (buffer-string)))))
      (kill-buffer (process-buffer proc))
      (setq mm-sync--process nil)
      (when (zerop code)
        (mm-sync--write file (seq-difference (mm-sync--read file)
                                             (process-get proc 'batch) #'equal)))
      (if (not (equal root mm-sync--root))
          (mm-sync--schedule)
        (setq mm-sync--paused (not (memq code '(0 3)))
              mm-sync--message (cond ((zerop code) "Synced")
                                     ((= code 3) (concat "Retry in 90s · " output))
                                     (t (concat "Paused · " output))))
        (cond ((zerop code)
               (mm-notes-update-index)
               (when (mm-sync--read file) (mm-sync--schedule)))
              (t (message "Notes: %s" mm-sync--message)
                 (when (= code 3) (mm-sync--schedule 90)))))
      (run-hooks 'mm-sync-status-change-hook))))

(defun mm-sync--start ()
  "Run one sync in the background if no edits or Git jobs are active."
  (setq mm-sync--timer nil)
  (when (and (mm-sync-enabled-p) (not mm-sync--paused) (not mm-sync--process))
    (let* ((default-directory mm-sync--root)
           (python (or (executable-find "python3") (executable-find "python")))
           (pending (mm-sync--read (mm-sync--file mm-sync--root ".eld")))
           (process-environment (copy-sequence process-environment)))
      (cond
       ((not (and python (executable-find "git")))
        (setq mm-sync--message "Install Python and Git in Termux")
        (message "%s" mm-sync--message))
       ((or (and (fboundp 'mm-review-busy-p) (mm-review-busy-p mm-sync--root))
            (seq-some (lambda (buf)
                        (and (buffer-modified-p buf) (buffer-file-name buf)
                             (not (file-remote-p (buffer-file-name buf)))
                             (file-in-directory-p (buffer-file-name buf) mm-sync--root)))
                      (buffer-list)))
        (setq mm-sync--message "Waiting for edits or Git")
        (mm-sync--schedule 15))
       (t
        (when-let* ((home (mm-termux-home)))
          (setenv "HOME" (directory-file-name home)))
        (setq mm-sync--process
              (make-process
               :name "notes-sync" :buffer (generate-new-buffer " *Notes sync*")
               :command (list python "-I" (expand-file-name "scripts/notes-sync.py" mm-root)
                              mm-sync--root (mm-sync--file mm-sync--root ".json"))
               :connection-type 'pipe :coding 'utf-8-unix :noquery t
               :sentinel #'mm-sync--finish))
        (process-put mm-sync--process 'root mm-sync--root)
        (process-put mm-sync--process 'batch pending)
        (process-send-string mm-sync--process (json-serialize (vconcat (mapcar #'vconcat pending))))
        (process-send-eof mm-sync--process)))
      (run-hooks 'mm-sync-status-change-hook))))

(defun mm-sync-now ()
  "Retry sync after reviewing a conflict or restoring connectivity."
  (interactive)
  (unless (mm-sync-enabled-p) (user-error "Enable sync for the Notes repository first"))
  (setq mm-sync--paused nil mm-sync--message "Checking...")
  (mm-sync--schedule 0))

(defun mm-sync-forget-pending ()
  "Clear the saved-file queue after reviewing moved or deleted notes.
Keep the repository, local commits and pinned destination intact.
Save any wanted changes again and use `mm-sync-now' to resume."
  (interactive)
  (unless (mm-sync-enabled-p) (user-error "No enrolled Notes repository"))
  (when mm-sync--process (user-error "Wait for the current sync to finish"))
  (let* ((file (mm-sync--file mm-sync--root ".eld"))
         (count (length (mm-sync--read file))))
    (when (zerop count) (user-error "No pending saves"))
    (when (yes-or-no-p
           (format "Forget all %d pending saves? Files and Git commits stay intact. " count))
      (mm-sync--write file nil)
      (when mm-sync--timer (cancel-timer mm-sync--timer))
      (setq mm-sync--timer nil mm-sync--paused t
            mm-sync--message "Queue cleared · Save wanted edits again, then Sync now")
      (message "%s" mm-sync--message))))

(defun mm-sync-enable (directory)
  "Enroll primary Notes DIRECTORY after explicit approval."
  (unless (mm-sync-eligible-p directory)
    (user-error "Select a dedicated Notes Git repository"))
  (setq mm-sync--root (file-name-as-directory (file-truename directory)))
  (mm-sync--write mm-sync--enrollment mm-sync--root)
  (mm-sync-now))

(defun mm-sync-disable ()
  "Stop future syncs.  Let any current transaction finish."
  (interactive)
  (when mm-sync--timer (cancel-timer mm-sync--timer))
  (setq mm-sync--root nil mm-sync--timer nil)
  (when (file-exists-p mm-sync--enrollment) (delete-file mm-sync--enrollment)))

(defun mm-sync--focus ()
  "Check for upstream changes on return to Emacs."
  (when (frame-focus-state) (mm-sync--schedule)))

(add-hook 'after-save-hook #'mm-sync--saved)
(add-function :after after-focus-change-function #'mm-sync--focus)
(unless noninteractive (mm-sync--schedule))

(provide 'mm-sync)
;;; mm-sync.el ends here
