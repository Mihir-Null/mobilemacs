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
    (let ((text (concat (mm-mode-line--name) (mm-mode-line--buttons))))
      (should (string-match-p "mm-test-buffer" text))
      (should (string-match-p "Edit" text))
      (should (string-match-p "✕" text)))))

(ert-deftest mm-home-renders-groups-and-buttons ()
  (with-current-buffer (mm-home-buffer)
    (let ((text (buffer-string)))
      (should (string-match-p "Mobilemacs" text))
      (should (string-match-p "Start" text))
      (should (string-match-p "Open" text)))
    (goto-char (point-min))
    (should (forward-button 1))))

(ert-deftest mm-home-predicate-hides-action ()
  (let ((mm-home-actions nil))
    (mm-home-add "Start" "Hidden" #'ignore (lambda () nil))
    (mm-home-add "Start" "Shown" #'ignore)
    (should (equal (mapcar #'cadr (mm-home--visible-actions "Start")) '("Shown")))))

(provide 'mm-ui-tests)
;;; mm-ui-tests.el ends here
