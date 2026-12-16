;;; mm-typst.el --- Inline Typst in read-only Org notes -*- lexical-binding: t; -*-

;;; Commentary:

;; Compile standalone Typst blocks one at a time, even across notes.
;; Never run Babel or write previews beside the notes.  Editing drops
;; the overlays and cancels any remaining work for the current buffer.

;;; Code:

(require 'org)
(require 'image)

(defcustom mm-typst-enabled t
  "Compile standalone Typst blocks in reading mode.
Turn this off before opening untrusted notes.  Restricting the project
root and excluding package imports is not a general-purpose sandbox."
  :type 'boolean
  :group 'mobilemacs)

(defvar-local mm-typst--overlays nil)
(defvar mm-typst--queue nil)
(defvar mm-typst--process nil)

(defun mm-typst--label (overlay message)
  "Show a short MESSAGE in place of OVERLAY's source."
  (overlay-put overlay 'display
               (propertize (concat "Typst · " (truncate-string-to-width message 60 nil nil "…"))
                           'face 'shadow)))

(defun mm-typst--image (overlay png)
  "Fit PNG to the note's text column at OVERLAY."
  (let* ((window (get-buffer-window (overlay-buffer overlay)))
         (width (- (window-body-width window t) (* 3 (frame-char-width)))))
    (overlay-put overlay 'display
                 (or (create-image png 'png t :width (max 1 width) :ascent 'center)
                     (error "PNG unavailable")))))

(defun mm-typst--finish (overlay proc chunks errors)
  "Display PNG CHUNKS or the first diagnostic from PROC at OVERLAY."
  (when (overlay-buffer overlay)
    (cond
     ((and chunks (zerop (process-exit-status proc)))
      (condition-case nil
          (mm-typst--image overlay (apply #'concat (nreverse chunks)))
        (error (mm-typst--label overlay "Cannot display PNG"))))
     (t
      (mm-typst--label
       overlay
       (with-current-buffer errors
         (goto-char (point-min))
         (if (re-search-forward "error: \\(.+\\)" nil t)
             (match-string-no-properties 1)
           "Preview failed · Edit to inspect")))))))

(defun mm-typst--compile (overlay)
  "Render one OVERLAY in a fresh, empty project root."
  (let* ((root (make-temp-file "mm-typst-" t))
         (default-directory (file-name-as-directory root))
         (errors (generate-new-buffer " *Typst diagnostics*"))
         (process-environment (copy-sequence process-environment))
         (size 0)
         chunks timer proc)
    ;; Typst has no offline flag.  Also block the package registry
    ;; through the proxy setting in case an indirect import slips by.
    (dolist (name '("https_proxy" "HTTPS_PROXY"))
      (setenv name "http://127.0.0.1:0"))
    (setenv "NO_PROXY" "")
    (setenv "no_proxy" "")
    (condition-case err
        (progn
          (setq proc
                (make-process
                 :name "mm-typst" :connection-type 'pipe :noquery t
                 :command (list "typst" "--color" "never" "compile" "--format" "png"
                                "--root" root "--package-path" root "--package-cache-path" root
                                "--ignore-system-fonts" "--diagnostic-format" "short"
                                "--jobs" "1" "--ppi" "216" "-" "-")
                 :coding '(binary . utf-8-unix) :stderr errors
                 :filter (lambda (p bytes)
                           (setq size (+ size (length bytes)))
                           (if (> size (* 4 1024 1024))
                               (delete-process p)
                             (push bytes chunks)))
                 :sentinel
                 (lambda (p _)
                   (when (memq (process-status p) '(exit signal))
                     (unwind-protect
                         (mm-typst--finish overlay p chunks errors)
                       (when timer (cancel-timer timer))
                       (kill-buffer errors)
                       (ignore-errors (delete-directory root t))
                       (setq mm-typst--process nil)
                       (mm-typst--next))))))
          (setq mm-typst--process proc)
          (process-put proc 'overlay overlay)
          (setq timer (run-at-time 10 nil #'delete-process proc))
          (process-send-string
           proc (concat "#set page(width: 312pt, height: auto, margin: 6pt, fill: white)\n"
                        "#set text(size: 11pt)\n" (overlay-get overlay 'mm-typst-source)))
          (process-send-eof proc))
      (error
       (mm-typst--label overlay (error-message-string err))
       (if proc
           (delete-process proc)
         (kill-buffer errors)
         (delete-directory root t))))))

(defun mm-typst--next ()
  "Start the next live block when the compiler is free."
  (while (and mm-typst--queue (not mm-typst--process))
    (let ((overlay (pop mm-typst--queue)))
      (when (overlay-buffer overlay)
        (condition-case err
            (mm-typst--compile overlay)
          (error (mm-typst--label overlay (error-message-string err))))))))

(defun mm-typst-clear ()
  "Restore source and stop preview work for this note."
  (interactive)
  (mapc #'delete-overlay mm-typst--overlays)
  (setq mm-typst--overlays nil)
  (when (and mm-typst--process
             (not (overlay-buffer (process-get mm-typst--process 'overlay))))
    (delete-process mm-typst--process)))

(defun mm-typst-show ()
  "Refresh standalone Typst blocks without modifying the Org note."
  (interactive)
  (mm-typst-clear)
  (when (and buffer-read-only (derived-mode-p 'org-mode))
    (add-hook 'kill-buffer-hook #'mm-typst-clear nil t)
    (add-hook 'change-major-mode-hook #'mm-typst-clear nil t)
    (let ((reason (cond ((not mm-typst-enabled) "Preview disabled")
                        ((not (executable-find "typst")) "Install typst in Termux")
                        ((not (and (display-images-p) (image-type-available-p 'png)))
                         "PNG display unavailable")))
          pending)
      (org-babel-map-src-blocks nil
        (when (equal (downcase lang) "typst")
          (let ((ov (make-overlay beg-block end-block)))
            (push ov mm-typst--overlays)
            (cond
             (reason (mm-typst--label ov reason))
             ((> (length body) 65536)
              (mm-typst--label ov "Block too large · Edit to inspect"))
             ((string-match-p "\\_<\\(?:import\\|include\\|eval\\)\\_>" body)
              (mm-typst--label ov "External code · Edit to inspect"))
             (t
              (mm-typst--label ov "Rendering…")
              (overlay-put ov 'mm-typst-source
                           (org-remove-indentation (substring-no-properties body)))
              (push ov pending))))))
      (setq mm-typst--queue (nconc mm-typst--queue (nreverse pending)))
      (mm-typst--next))))

(provide 'mm-typst)
;;; mm-typst.el ends here
