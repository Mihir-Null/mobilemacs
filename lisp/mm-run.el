;;; mm-run.el --- Explicit one-shot runs without changing the note -*- lexical-binding: t; -*-

;;; Code:

(require 'org)
(require 'org-element)
(require 'mm-modeline)

(defun mm-run--program (language)
  "Select a local interpreter for LANGUAGE, never a note-provided command."
  (pcase (downcase language)
    ("python" (or (executable-find "python3") (executable-find "python")
                  (user-error "Install Python in Termux with pkg install python")))
    ((or "sh" "shell" "bash") (or (executable-find "bash") (user-error "Install Bash")))
    ("zsh" (or (executable-find "zsh") (user-error "Install Zsh")))
    (_ (user-error "Run supports Python and shell.  Use an export for Quarto or Typst"))))

(defun mm-run--source ()
  "Return (LANGUAGE CODE) from a source block or ordinary script."
  (if (derived-mode-p 'org-mode)
      (let ((block (org-element-at-point)))
        (unless (eq (org-element-type block) 'src-block)
          (user-error "Tap inside a Python or shell block first"))
        (let ((body (org-element-property :value block)))
          (when (string-match-p "\\_<ojs_define[ \t]*(" body)
            (user-error "This cell needs Quarto.  Open the HTML export"))
          (list (org-element-property :language block)
                (org-remove-indentation body))))
    (list (cond ((derived-mode-p 'python-mode 'python-ts-mode) "python")
                ((and buffer-file-name (string-suffix-p ".zsh" buffer-file-name)) "zsh")
                ((derived-mode-p 'sh-mode 'bash-ts-mode) "bash")
                (t (user-error "Open a Python or shell script")))
          (buffer-substring-no-properties (point-min) (point-max)))))

(defun mm-run-stop ()
  "Stop the current script."
  (interactive)
  (when-let* ((process (get-buffer-process (current-buffer))))
    (delete-process process)))

(defun mm-run ()
  "Run the current trusted block or script in a fresh process after confirmation.
Use the visible buffer contents and ignore Babel header arguments and sessions."
  (interactive)
  (when (or (file-remote-p default-directory)
            (string-prefix-p "/content/" default-directory))
    (user-error "Open a local checkout to run code"))
  (pcase-let* ((`(,lang ,code) (mm-run--source))
               (program (mm-run--program lang))
               (directory default-directory)
               (name "*Mobilemacs output*"))
    (when (get-buffer-process name)
      (user-error "Stop the running script in %s first" name))
    (when (yes-or-no-p (format "Run %s from %s in %s with full app access? "
                               lang (buffer-name) (abbreviate-file-name directory)))
      (let ((output (get-buffer-create name)))
        (with-current-buffer output
          (let ((inhibit-read-only t))
            (erase-buffer)
            (special-mode)
            (setq default-directory directory)
            (visual-line-mode 1)
            (mm-mode-line-add-button "Stop" #'mm-run-stop "Stop script")
            (insert (propertize (concat lang "  ·  " (abbreviate-file-name directory) "\n\n")
                                'face 'shadow))))
        (let ((proc (make-process
                     :name "mm-run" :buffer output :noquery t :connection-type 'pipe
                     :command (if (equal (downcase lang) "python")
                                  (list program "-u" "-") (list program "-s"))
                     :coding 'utf-8-unix
                     :sentinel
                     (lambda (process event)
                       (when (buffer-live-p (process-buffer process))
                         (with-current-buffer (process-buffer process)
                           (let ((inhibit-read-only t))
                             (save-excursion
                               (goto-char (point-max))
                               (insert "\n" (propertize (string-trim event) 'face 'shadow)))
                             (setq mm-mode-line-buttons nil)
                             (force-mode-line-update))))))))
          (process-send-string proc (concat code "\n"))
          (process-send-eof proc)
          (pop-to-buffer-same-window output))))))

(provide 'mm-run)
;;; mm-run.el ends here
