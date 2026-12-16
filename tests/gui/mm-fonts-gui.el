;;; mm-fonts-gui.el --- Check rendered font choices -*- lexical-binding: t; -*-

(require 'ert)
(require 'mm-fonts)

(ert-deftest mm-fonts-graphical-prose-code-and-math-after-theme-switch ()
  "Inspect real glyphs when the four optional font families are installed."
  (let ((families (font-family-list))
        (themes (copy-sequence custom-enabled-themes)))
    (skip-unless (seq-every-p
                  (lambda (name) (member name families))
                  '("JetBrainsMono Nerd Font Mono" "DejaVu Serif" "Roboto" "DejaVu Sans")))
    (save-window-excursion
      (with-temp-buffer
        (switch-to-buffer (current-buffer))
        (org-mode)
        (insert "Prose ∑\n| Column |\n#+begin_src text\nExample\n#+end_src\n")
        (unwind-protect
            (dolist (theme '(modus-operandi modus-vivendi))
              (mapc #'disable-theme custom-enabled-themes)
              (load-theme theme t)
              (font-lock-ensure)
              (goto-char (point-min))
              (redisplay t)
              (should (equal (face-attribute 'mm-ui-primary :family nil 'default) "Roboto"))
              (dolist (pair '(("Prose" . "DejaVu Serif") ("∑" . "DejaVu Sans")
                              ("Column" . "JetBrainsMono Nerd Font Mono")
                              ("Example" . "JetBrainsMono Nerd Font Mono")))
                (search-forward (car pair))
                (should (equal (symbol-name (font-get (font-at (1- (point))) :family)) (cdr pair)))))
          (mapc #'disable-theme custom-enabled-themes)
          (mapc #'enable-theme (reverse themes)))))))

(provide 'mm-fonts-gui)
;;; mm-fonts-gui.el ends here
