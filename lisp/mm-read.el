;;; mm-read.el --- Mobilemacs: read first, edit on request -*- lexical-binding: t; -*-

;;; Commentary:

;; On a phone most files are opened to be read.  Mobilemacs opens
;; existing files read-only, so a tap moves the cursor or follows a link
;; without the on-screen keyboard covering half the screen.  The mode
;; line gets an [Edit] button; in edit mode it becomes [Done], which
;; saves and goes back to reading.
;;
;; Org files get a reading layout: indented headings, hidden markup and
;; drawers, proportional text with code and tables in a fixed font, and
;; tapping a heading folds or unfolds it.

;;; Code:

(require 'mm-core)
(require 'face-remap)
(require 'mm-modeline)
(require 'mm-typst)
(declare-function mm-notes-file-p "mm-notes")
(declare-function mm-fonts-read "mm-fonts")

(defvar touch-screen-set-point-commands)

(defcustom mm-read-first t
  "Which existing files open read-only.
t means every file, `notes' only files under `org-directory', nil none."
  :type '(choice (const :tag "All files" t)
                 (const :tag "Notes only" notes)
                 (const :tag "None" nil))
  :group 'mobilemacs)

(defcustom mm-read-variable-pitch t
  "Non-nil means Org and Markdown prose uses a proportional font."
  :type 'boolean
  :group 'mobilemacs)

;; Desktop Helheim embeds an absolute macOS master path in some Org files.
;; The phone renders local blocks and never needs that machine's path.
(add-to-list 'ignored-local-variables 'typst-preview--master-file)

;;; Read-only by default

(defun mm-read--wanted-p ()
  "Return non-nil when the visited file should open read-only."
  (and buffer-file-name
       (file-exists-p buffer-file-name)
       (pcase mm-read-first
         ('t t)
         ('notes (or (and (boundp 'org-directory) org-directory
                          (file-in-directory-p buffer-file-name org-directory))
                     (and (fboundp 'mm-notes-file-p)
                          (mm-notes-file-p buffer-file-name))))
         (_ nil))))

(defun mm-read--find-file ()
  "Open the visited file read-only when `mm-read-first' says so.
Add the Edit/Done button to the mode line in every file buffer."
  (when buffer-file-name
    (mm-mode-line-add-button #'mm-read--button-label #'mm-read-toggle-edit
                             "Switch between reading and editing")
    (when (mm-read--wanted-p)
      (read-only-mode 1))))

(add-hook 'find-file-hook #'mm-read--find-file)

(defun mm-read--button-label ()
  "Label of the mode line's edit button."
  (if buffer-read-only "Edit" "Done"))

(defun mm-read-toggle-edit ()
  "Start editing this buffer, or save it and go back to reading."
  (interactive)
  (if buffer-read-only
      (progn
        (read-only-mode -1)
        (when (fboundp 'mm-keyboard-show) (mm-keyboard-show))
        (message "Editing: tap Done to save and read"))
    (when (and buffer-file-name (buffer-modified-p))
      (save-buffer))
    (read-only-mode 1)
    (frame-toggle-on-screen-keyboard (selected-frame) t)
    (message "Reading")))

(declare-function mm-keyboard-show "mm-keyboard")

;;; Org reading layout

(defvar org-startup-indented)
(defvar org-hide-emphasis-markers)
(defvar org-pretty-entities)
(defvar org-ellipsis)
(defvar org-startup-folded)
(defvar org-hide-leading-stars)
(defvar org-image-actual-width)
(defvar org-startup-with-inline-images)
(defvar org-cycle-hide-drawer-startup)
(defvar org-return-follows-link)
(defvar org-hidden-keywords)
(defvar org-mouse-1-follows-link)
(declare-function org-at-heading-p "org")
(declare-function org-cycle "org-cycle")
(declare-function org-fold-hide-drawer-all "org-fold")

(with-eval-after-load 'org
  (setq org-startup-indented t
        org-hide-emphasis-markers t
        org-pretty-entities t
        org-hide-leading-stars t
        org-ellipsis " ..."
        org-startup-folded 'showall
        org-cycle-hide-drawer-startup t
        org-startup-with-inline-images t
        org-image-actual-width '(0.9)   ; fraction of the window
        org-return-follows-link t
        org-mouse-1-follows-link t
        ;; Show the title, not "#+title:".
        org-hidden-keywords '(title subtitle author date))
  (set-face-attribute 'org-document-title nil :height 1.35))

(defun mm-read-org-tap (event)
  "Handle a tap (EVENT) in Org: on a heading in read mode, fold it.
Elsewhere, or while editing, move point like `mouse-set-point'."
  (interactive "e")
  (let* ((posn (event-start event))
         (window (posn-window posn))
         (pos (posn-point posn)))
    (if (and (windowp window) pos
             (with-current-buffer (window-buffer window)
               (and buffer-read-only
                    (save-excursion (goto-char pos) (org-at-heading-p)))))
        (progn
          (select-window window)
          (goto-char pos)
          (org-cycle))
      (mouse-set-point event))))

;; The keyboard opens after taps that run a command in this list.
(with-eval-after-load 'touch-screen
  (add-to-list 'touch-screen-set-point-commands #'mm-read-org-tap))

(defun mm-read--fixed-pitch-faces ()
  "Keep code, tables and metadata monospaced in proportional prose."
  (dolist (face '(org-block org-block-begin-line org-block-end-line org-code
                  org-verbatim org-table org-formula org-meta-line
                  org-property-value org-special-keyword org-drawer
                  org-date org-checkbox org-indent line-number
                  markdown-code-face markdown-pre-face markdown-table-face
                  markdown-inline-code-face))
    (when (facep face)
      ;; Keep the theme's colors and the buffer's code face on theme switches.
      (face-remap-add-relative face 'fixed-pitch))))

(defvar org-mode-map)
(with-eval-after-load 'org
  (keymap-set org-mode-map "<mouse-1>" #'mm-read-org-tap))

(defun mm-read--hide-file-drawer ()
  "Hide the property drawer at the top of the file while reading.
It holds the note's ID, which matters to links but not to a reader.  The
drawer reappears in edit mode."
  (save-excursion
    (goto-char (point-min))
    (while (and (not (eobp)) (looking-at-p "^[ \t]*\\(#\\+\\|$\\)"))
      (forward-line 1))
    (when (looking-at "^[ \t]*:PROPERTIES:[ \t]*$")
      (let ((start (point)))
        (when (re-search-forward "^[ \t]*:END:[ \t]*\n?" nil t)
          (let ((ov (make-overlay start (point))))
            (overlay-put ov 'invisible 'mm-read-drawer)
            (overlay-put ov 'evaporate t))))))
  (mm-read--update-invisibility))

(defun mm-read--update-invisibility ()
  "Show reading-only hidden parts when editing, hide them when reading."
  (if buffer-read-only
      (add-to-invisibility-spec 'mm-read-drawer)
    (remove-from-invisibility-spec 'mm-read-drawer)))

(add-hook 'read-only-mode-hook #'mm-read--update-invisibility)

(defun mm-read--render ()
  "Keep markup out of the reader, and the complete source in Edit."
  (save-excursion
    (save-restriction
      (widen)
      (remove-overlays nil nil 'mm-reader t)
      (if (not buffer-read-only)
          (mm-typst-clear)
        ;; Compile automatically only in the user's local note collections.
        (let ((mm-typst-enabled (and mm-typst-enabled buffer-file-name
                                     (not (file-remote-p buffer-file-name))
                                     (not (string-prefix-p "/content/" buffer-file-name))
                                     (fboundp 'mm-notes-file-p)
                                     (mm-notes-file-p buffer-file-name))))
          (mm-typst-show))
        ;; OJS runs in Quarto's browser runtime.  Offer the HTML view above.
        (org-babel-map-src-blocks nil
          (when (member (downcase lang) '("ojs" "observablejs"))
            (let ((ov (make-overlay beg-block end-block)))
              (overlay-put ov 'mm-reader t)
              (overlay-put ov 'display
                           (propertize "Interactive cell · view in HTML" 'face 'shadow)))))
        (goto-char (point-min))
        (let ((case-fold-search t))
          (while (re-search-forward
                  (rx bol "#+" (or "quarto_options" "quarto_frontmatter"
                                   "quarto_html_options" "startup" "filetags")
                      ":" (* nonl) (optional "\n")) nil t)
            (let ((ov (make-overlay (match-beginning 0) (match-end 0))))
              (overlay-put ov 'mm-reader t)
              (overlay-put ov 'invisible 'mm-read-drawer))))))))

(defun mm-read--org-setup ()
  "Reading layout for an Org buffer."
  (mm-read--hide-file-drawer)
  (when buffer-file-name
    (setq-local line-spacing 0.16)
    (add-hook 'read-only-mode-hook #'mm-read--render nil t)
    (add-hook 'after-revert-hook #'mm-read--render nil t))
  (mm-read--prose-setup))

(defun mm-read--prose-setup ()
  "Select the reading face while keeping tables and code fixed-width."
  (when mm-read-variable-pitch
    (mm-read--fixed-pitch-faces)
    (if (fboundp 'mm-fonts-read) (mm-fonts-read) (variable-pitch-mode 1))))

(add-hook 'org-mode-hook #'mm-read--org-setup)
(add-hook 'markdown-mode-hook #'mm-read--prose-setup)

(provide 'mm-read)
;;; mm-read.el ends here
