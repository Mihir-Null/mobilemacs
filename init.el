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

;; A file named private.el next to init.el is loaded before the modules,
;; so it can set any `mm-' option.  It is ignored by git.
(load (expand-file-name "private.el" mm-root) t t)

;;; Packages

(require 'package)
(setq package-archives
      '(("gnu"    . "https://elpa.gnu.org/packages/")
        ("nongnu" . "https://elpa.nongnu.org/nongnu/")
        ("melpa"  . "https://melpa.org/packages/"))
      package-archive-priorities '(("gnu" . 3) ("nongnu" . 2) ("melpa" . 1)))

(defvar mm-install-packages (not (getenv "MOBILEMACS_NO_INSTALL"))
  "Non-nil means `use-package' :ensure installs missing packages.
Set the environment variable MOBILEMACS_NO_INSTALL to run offline;
modules then skip the packages that are not installed.")

(require 'use-package)
(setq use-package-always-ensure nil
      use-package-expand-minimally t)

(defvar mm--archives-refreshed nil
  "Non-nil once the archive index was refreshed in this session.")

(defun mm-ensure-package (name &rest _)
  "Install package NAME unless installed; return non-nil if available.
Used as `use-package-ensure-function'.  Refreshes the archive index at
most once, and only when a package is missing, so a start that
installs nothing touches no network."
  (let ((pkg (if (consp name) (car name) name)))
    (cond
     ((or (package-installed-p pkg) (locate-library (symbol-name pkg))) t)
     ((not mm-install-packages) nil)
     (t
      (condition-case err
          (progn
            (unless mm--archives-refreshed
              (package-refresh-contents)
              (setq mm--archives-refreshed t))
            (package-install pkg)
            t)
        (error
         (display-warning 'mobilemacs
                          (format "Could not install %s: %s"
                                  pkg (error-message-string err)))
         nil))))))

(setq use-package-ensure-function #'mm-ensure-package)

;;; Modules

(defvar mm-modules
  '(mm-core
    mm-platform
    mm-touch
    mm-keyboard
    mm-toolbar
    mm-modeline
    mm-home
    mm-sidebar
    mm-read
    mm-notes)
  "Modules to load from lisp/, in order.
Remove one in private.el to turn that feature off.")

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
