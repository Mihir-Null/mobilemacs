;;; mm-fonts-tests.el --- Font selection and Android aliases -*- lexical-binding: t; -*-

(require 'ert)
(require 'mm-fonts)
(require 'mm-read)
(defvar sfnt-default-family-alist)

(ert-deftest mm-fonts-prefer-the-fixed-width-variant ()
  (should (equal (mm-fonts--choose 'code '("DejaVu Sans Mono" "JetBrainsMono Nerd Font"
                                           "JetBrainsMono Nerd Font Mono"))
                 "JetBrainsMono Nerd Font Mono"))
  (should (equal (mm-fonts--choose 'code '("JetBrainsMono NFM")) "JetBrainsMono NFM"))
  (should (equal (mm-fonts--choose 'reader '("Noto Serif")) "Noto Serif"))
  (should-not (mm-fonts--choose 'code '("Roboto"))))

(ert-deftest mm-fonts-do-not-change-terminal-frames ()
  (cl-letf (((symbol-function 'display-graphic-p) #'ignore)
            ((symbol-function 'font-family-list)
             (lambda (&rest _) (ert-fail "Attempted terminal font lookup"))))
    (mm-fonts--apply (selected-frame))))

(ert-deftest mm-fonts-preserve-android-alias-until-serif-is-installed ()
  (let ((sfnt-default-family-alist '(("DejaVu Serif" . "Noto Serif")
                                     ("Sans Serif" . "Roboto")))
        (available nil) calls)
    (cl-letf (((symbol-function 'mm-android-p) (lambda () t))
              ((symbol-function 'display-graphic-p) (lambda (_) t))
              ((symbol-function 'font-family-list) (lambda (_) available))
              ((symbol-function 'set-face-attribute)
               (lambda (face _frame attr value) (push (list face attr value) calls))))
      (mm-fonts--apply (selected-frame))
      (should-not calls)
      (should (assoc "DejaVu Serif" sfnt-default-family-alist))
      (setq available '("DejaVu Serif" "Roboto" "JetBrainsMono NFM"))
      (mm-fonts--apply (selected-frame))
      (should (equal sfnt-default-family-alist '(("Sans Serif" . "Roboto"))))
      (should (member '(mm-fonts-prose :family "DejaVu Serif") calls))
      (should (member '(variable-pitch :family "Roboto") calls))
      (should (member '(fixed-pitch :family "JetBrainsMono NFM") calls))
      (should (member '(default :family "JetBrainsMono NFM") calls)))))

(ert-deftest mm-fonts-note-typography-is-buffer-local ()
  (let ((inherit (face-attribute 'org-table :inherit)))
    (with-temp-buffer
      (org-mode)
      (should (assq 'org-table face-remapping-alist))
      (should (assq 'org-block face-remapping-alist))
      (should (equal inherit (face-attribute 'org-table :inherit))))
    (let ((mm-read-variable-pitch nil))
      (with-temp-buffer
        (org-mode)
        (should-not (assq 'org-table face-remapping-alist))))))

(provide 'mm-fonts-tests)
;;; mm-fonts-tests.el ends here
