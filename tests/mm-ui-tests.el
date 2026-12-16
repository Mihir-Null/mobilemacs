;;; mm-ui-tests.el --- Tests for tool bar, mode line and home screen -*- lexical-binding: t; -*-

;;; Code:

(require 'ert)
(require 'mm-home)
(require 'mm-modeline)

(ert-deftest mm-toolbar-has-default-buttons-in-order ()
  (let ((keys (mapcar #'cadr mm-toolbar-buttons)))
    (should (equal (seq-take keys 3) '(mm-back mm-home mm-sidebar)))
    (should (lookup-key (default-value 'tool-bar-map) [mm-save]))))

(ert-deftest mm-toolbar-add-replaces-same-key ()
  (let ((mm-toolbar-buttons mm-toolbar-buttons)
        (tool-bar-map tool-bar-map))
    (mm-toolbar-add 5 'mm-save "Keep" "save" #'ignore "x")
    (should (= 1 (seq-count (lambda (b) (eq (cadr b) 'mm-save)) mm-toolbar-buttons)))
    (should (eq (cadr (car mm-toolbar-buttons)) 'mm-save))))

(ert-deftest mm-mode-line-renders ()
  (with-temp-buffer
    (rename-buffer "mm-test-buffer" t)
    (mm-mode-line-add-button "Edit" #'ignore "edit")
    ;; `format-mode-line' returns "" in batch mode; call the segments.
    (let ((text (mm-mode-line--bar)))
      (should (string-match-p "Home" text))
      (should (string-match-p "Edit" text))
      (should (string-match-p "More" text)))))

(ert-deftest mm-home-renders-groups-and-buttons ()
  (with-current-buffer (mm-home-buffer)
    (let ((text (buffer-string)))
      (should (string-match-p "Mobilemacs" text))
      (should (string-match-p "Search" text))
      (should (string-match-p "Open" text)))
    (goto-char (point-min))
    (should (forward-button 1))))

(ert-deftest mm-home-predicate-hides-action ()
  (let ((mm-home-actions nil))
    (mm-home-add "Start" "Hidden" #'ignore (lambda () nil))
    (mm-home-add "Start" "Shown" #'ignore)
    (should (equal (mapcar #'cadr (mm-home--visible-actions "Start")) '("Shown")))))

(ert-deftest mm-nav-tabs-are-text-and-fully-tappable ()
  (with-temp-buffer
    (setq-local mm-ui-tab 'projects)
    (let ((bar (mm-mode-line--bar)))
      (should (equal (split-string bar) '("Home" "Library" "Projects" "Notes")))
      (should (eq (get-text-property (string-match "Projects" bar) 'face bar)
                  'mm-ui-primary))
      (dotimes (i (length bar))
        (let ((map (get-text-property i 'local-map bar)))
          (should (memq (lookup-key map [mode-line mouse-1])
                        '(mm-home mm-library mm-projects mm-notes-panel))))))))

(ert-deftest mm-ui-grid-preserves-actions-across-rotation ()
  (save-window-excursion
    (with-temp-buffer
      (switch-to-buffer (current-buffer))
      (let ((width 800) (hits 0))
        (cl-letf (((symbol-function 'window-body-width) (lambda (&rest _) width)))
          (mm-ui-heading "Rotation")
          (dotimes (_ 2)
            (mm-ui-actions (list (list "Open note" (lambda () (cl-incf hits)))
                                 (list "Add folder" #'ignore))))
          (dolist (w '(18 800 18 800))
            (setq width w)
            (mm-ui--resize (selected-window))
            (goto-char (point-min))
            (should (= 2 (how-many "Open note")))
            (should (= 2 (how-many "Add folder")))
            (search-forward "Open note")
            (button-activate (button-at (1- (point))))
            (should (eq (> width 18) (and (search-forward "Add folder" (line-end-position) t) t)))))
        (should (= hits 4))))))

(provide 'mm-ui-tests)
;;; mm-ui-tests.el ends here
