;;; init.el --- Mobilemacs: entry point -*- lexical-binding: t; -*-

;;; Commentary:

;; Mobilemacs is a set of small modules in lisp/.  This file sets up
;; package.el and loads the modules listed in `mm-modules', in order.
;;
;; A module that fails to load is recorded in `mm-load-errors' and
;; reported once startup ends; the modules after it still load.  On a
;; phone a half-working editor is much better than a broken one.

;;; Code:

(defconst mm-root (file-name-directory (or load-file-name buffer-file-name))
  "Directory of the Mobilemacs checkout.")

(add-to-list 'load-path (expand-file-name "lisp" mm-root))

;; Keep Customize's output out of this repository.
(setq custom-file (locate-user-emacs-file "var/custom.el"))
(make-directory (file-name-directory custom-file) t)
(load custom-file t t)

;;; Packages
;;
;; Plain package.el.  Modules ask for a package with `mm-package'
;; (mm-core.el), which installs it on first use and skips the feature
;; when that fails, e.g. offline.

(require 'package)
(setq package-archives
      '(("gnu"    . "https://elpa.gnu.org/packages/")
        ("nongnu" . "https://elpa.nongnu.org/nongnu/")
        ("melpa"  . "https://melpa.org/packages/"))
      package-archive-priorities '(("gnu" . 3) ("nongnu" . 2) ("melpa" . 1)))

;;; Modules

(defvar mm-modules
  '(mm-core
    mm-fonts
    mm-ui
    mm-platform
    mm-touch
    mm-keyboard
    mm-toolbar
    mm-modeline
    mm-home
    mm-sidebar
    mm-read
    mm-notes
    mm-completion
    mm-review
    mm-agent
    mm-library
    mm-projects
    mm-sync)
  "Modules to load from lisp/, in order.
Remove one in private.el to turn that feature off.")

;; A file named private.el next to init.el is loaded before the modules,
;; so it can set any `mm-' option.  It is ignored by git.
(load (expand-file-name "private.el" mm-root) t t)

(defvar mm-load-errors nil
  "Alist of (MODULE . ERROR-MESSAGE) for modules that failed to load.")

(dolist (module mm-modules)
  (condition-case err
      (require module)
    (error
     (push (cons module (error-message-string err)) mm-load-errors))))

(add-hook 'emacs-startup-hook
          (lambda ()
            (dolist (failure (reverse mm-load-errors))
              (display-warning 'mobilemacs
                               (format "Module %s failed: %s"
                                       (car failure) (cdr failure))
                               :error))))

;;; init.el ends here
