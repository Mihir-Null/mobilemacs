;;; mm-completion.el --- Mobilemacs: minibuffer completion for touch -*- lexical-binding: t; -*-

;;; Commentary:

;; The same completion stack as the desktop (Vertico, Orderless,
;; Marginalia), tuned for a phone:
;;
;; - candidates can be tapped (`vertico-mouse-mode');
;; - the list has a fixed height, so it does not jump while typing;
;; - the on-screen keyboard opens with the minibuffer.
;;
;; Without the packages (offline first start), the built-in
;; `fido-vertical-mode' takes over.

;;; Code:

(require 'mm-core)

(defvar vertico-count)
(defvar vertico-resize)
(defvar vertico-cycle)
(defvar completion-styles)
(defvar completion-category-overrides)
(declare-function vertico-mode "vertico")
(declare-function vertico-mouse-mode "vertico-mouse")
(declare-function marginalia-mode "marginalia")
(declare-function mm-keyboard-show "mm-keyboard")

(setq completion-ignore-case t
      read-buffer-completion-ignore-case t
      read-file-name-completion-ignore-case t)

(defcustom mm-install-completion-packages (not (mm-android-p))
  "Download completion packages at startup.  Android starts offline by default."
  :type 'boolean
  :group 'mobilemacs)

(let ((mm-install-packages (and mm-install-packages mm-install-completion-packages)))
  (unless (mm-package vertico
            (setq vertico-count 8
                  vertico-resize nil
                  vertico-cycle t)
            (vertico-mode 1)
            (require 'vertico-mouse)
            (vertico-mouse-mode 1))
    (fido-vertical-mode 1))

  (mm-package orderless
    (setq completion-styles '(orderless basic)
          completion-category-overrides '((file (styles basic partial-completion)))))

  (mm-package marginalia
    (marginalia-mode 1)))

;; Prompts expect typing: bring up the keyboard.
(defun mm-completion--show-keyboard ()
  "Show the on-screen keyboard when the minibuffer opens."
  (when (fboundp 'mm-keyboard-show)
    (mm-keyboard-show)))

(add-hook 'minibuffer-setup-hook #'mm-completion--show-keyboard)

(provide 'mm-completion)
;;; mm-completion.el ends here
