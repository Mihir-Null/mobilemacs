;;; shots.el --- Scenes for tests/screenshot.sh -*- lexical-binding: t; -*-

;;; Commentary:

;; Each scene sets up the frame, then `mm-shot' saves the whole screen.
;; Runs inside the GUI Emacs started by tests/screenshot.sh.

;;; Code:

(defvar mm-shot-dir (getenv "MM_SHOT_DIR"))
(defvar mm-shot-root (getenv "MM_ROOT"))

(defun mm-shot (name)
  "Redisplay, then save a screenshot of the screen as NAME.png."
  (redisplay t)
  (sit-for 0.5)
  (redisplay t)
  (call-process "import" nil nil nil "-window" "root"
                (expand-file-name (concat name ".png") mm-shot-dir)))

(defun mm-shot-in-minibuffer (name command)
  "Run COMMAND, screenshot its minibuffer as NAME, then cancel it."
  (run-at-time 1 nil (lambda ()
                       (mm-shot name)
                       (abort-recursive-edit)))
  (condition-case nil
      (call-interactively command)
    (quit nil)))

(defun mm-shot-run ()
  "Render every scene, then exit."
  (condition-case err
      (progn
        ;; Fill the virtual screen exactly, like an Android activity.
        (set-frame-parameter nil 'fullscreen 'fullboth)
        (sit-for 1)
        (mm-home)
        (mm-shot "01-home")
        (find-file (expand-file-name "tests/fixtures/notes/emacs-on-android.org"
                                     mm-shot-root))
        (goto-char (point-min))
        (mm-shot "02-note")
        (when (fboundp 'mm-sidebar-toggle)
          (mm-sidebar-toggle)
          (mm-shot "03-sidebar")
          (mm-sidebar-toggle))
        (mm-notes-update-index)
        (mm-notes-backlinks)
        (mm-shot "04-backlinks")
        (delete-other-windows)
        (mm-shot-in-minibuffer "05-find-note" #'mm-notes-find)
        (when (require 'magit nil t)
          (magit-status-setup-buffer mm-shot-root)
          (mm-shot "06-magit"))
        (mm-home-toggle-dark)
        (mm-home)
        (mm-shot "07-home-dark"))
    (error (message "Shot failed: %S" err)
           (with-temp-file (expand-file-name "error.txt" mm-shot-dir)
             (insert (format "%S" err)))))
  (kill-emacs 0))

(mm-shot-run)

;;; shots.el ends here
