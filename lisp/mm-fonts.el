;;; mm-fonts.el --- Font choices for the paired Android app -*- lexical-binding: t; -*-

;;; Code:

(require 'mm-core)
(require 'face-remap)

(defvar sfnt-default-family-alist)
(declare-function set-fontset-font "fontset.c")
(declare-function mm-home-add "mm-home")

(defcustom mm-font-families
  '((code "JetBrainsMono Nerd Font Mono" "JetBrainsMono NFM"
          "JetBrainsMono Nerd Font" "JetBrainsMono NF" "DejaVu Sans Mono")
    (reader "DejaVu Serif" "Noto Serif")
    (ui "Roboto")
    (symbols "DejaVu Sans"))
  "Font families by role in order of preference, applied on graphical frames.
Leave a list empty to keep the existing face.  Restart after installing fonts."
  :type '(alist :key-type symbol :value-type (repeat string))
  :group 'mobilemacs)

(defface mm-fonts-prose '((t :inherit variable-pitch))
  "Body of a note, separate from navigation and controls." :group 'mobilemacs)

(defface mm-fonts-math '((t :inherit default))
  "Unicode math operators in note text." :group 'mobilemacs)

(defconst mm-fonts--ranges
  '((#x2190 . #x22ff) (#x27f0 . #x27ff) #x25cc #x2715)
  "Arrows, mathematical operators and the old navigation symbols.")

(defvar mm-fonts--symbol-family nil
  "Family already prepended to the shared default fontset.")

(defun mm-fonts--choose (role available)
  "Find the first installed family for ROLE in AVAILABLE."
  (seq-find (lambda (name) (member name available))
            (alist-get role mm-font-families)))

(defun mm-fonts--apply (frame)
  "Apply the installed families to graphical FRAME without changing sizes."
  (when (display-graphic-p frame)
    (let* ((families (font-family-list frame))
           (code (mm-fonts--choose 'code families))
           (ui (mm-fonts--choose 'ui families))
           (reader (mm-fonts--choose 'reader families))
           (symbols (mm-fonts--choose 'symbols families)))
      ;; Emacs on Android normally replaces requests for DejaVu Serif
      ;; with Noto Serif, even when the real family has been installed.
      (when (and (mm-android-p) (equal reader "DejaVu Serif")
                 (boundp 'sfnt-default-family-alist))
        (setq sfnt-default-family-alist
              (assoc-delete-all reader (copy-tree sfnt-default-family-alist))))
      (when code
        (set-face-attribute 'default frame :family code)
        (set-face-attribute 'fixed-pitch frame :family code))
      (when ui (set-face-attribute 'variable-pitch frame :family ui))
      (when reader (set-face-attribute 'mm-fonts-prose frame :family reader))
      (when symbols
        (set-face-attribute 'mm-fonts-math frame :family symbols)
        (unless (equal symbols mm-fonts--symbol-family)
          (dolist (range mm-fonts--ranges)
            (set-fontset-font t range (font-spec :family symbols) frame 'prepend))
          (setq mm-fonts--symbol-family symbols))))))

(defun mm-fonts--refresh (&rest _)
  "Restore the font choices after a theme switch."
  (mapc #'mm-fonts--apply (frame-list)))

(defun mm-fonts-read ()
  "Use the reading face for prose and preserve existing markup and code faces."
  (buffer-face-set 'mm-fonts-prose)
  ;; The default ASCII font can win over the fontset for symbols it
  ;; already covers.  Prefer Sans in otherwise unstyled note text.
  (when mm-fonts--symbol-family
    (font-lock-add-keywords nil '(("[←-⋿⟰-⟿]+" (0 'mm-fonts-math))) 'append)))

(defun mm-fonts-status ()
  "Show the active families for this frame."
  (interactive)
  (message "Code  %s\nReader  %s\nInterface  %s\nMath  %s"
           (face-attribute 'fixed-pitch :family nil 'default)
           (face-attribute 'mm-fonts-prose :family nil 'default)
           (face-attribute 'variable-pitch :family nil 'default)
           (or mm-fonts--symbol-family "System fallback")))

(with-eval-after-load 'mm-home
  (mm-home-add "View" "Fonts" #'mm-fonts-status))
(add-hook 'after-make-frame-functions #'mm-fonts--apply)
(add-hook 'enable-theme-functions #'mm-fonts--refresh)
(mm-fonts--refresh)

(provide 'mm-fonts)
;;; mm-fonts.el ends here
