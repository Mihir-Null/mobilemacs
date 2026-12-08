;;; mm-touch-tests.el --- Tests for mm-touch -*- lexical-binding: t; -*-

;;; Code:

(require 'ert)
(require 'mm-touch)

(ert-deftest mm-touch-swipe-direction-classifies ()
  (let ((mm-touch-swipe-min-fraction 0.3)
        (mm-touch-swipe-ratio 2.0))
    (should (eq (mm-touch-swipe-direction -400 20 1000) 'left))
    (should (eq (mm-touch-swipe-direction 400 -20 1000) 'right))
    ;; Too short.
    (should-not (mm-touch-swipe-direction 200 0 1000))
    ;; Too diagonal: that was a scroll.
    (should-not (mm-touch-swipe-direction 400 300 1000))))

(ert-deftest mm-touch-tool-movement-reads-tool-list ()
  (let* ((window (selected-window))
         (start (posn-at-x-y 10 10 window))
         (tool (list 0 window '(10 . 10) 'scroll start
                     nil nil nil nil '(-390 . 25))))
    (should (equal (mm-touch--tool-movement tool) (list window -400 15)))
    (should-not (mm-touch--tool-movement '(0 nil nil scroll nil)))))

(ert-deftest mm-touch-swipe-runs-buffer-local-command ()
  (let ((ran nil))
    (with-temp-buffer
      (set-window-buffer (selected-window) (current-buffer))
      (setq-local mm-touch-swipe-left-function
                  (lambda () (interactive) (setq ran 'left)))
      (mm-touch--run-swipe (selected-window) 'left))
    (should (eq ran 'left))))

(ert-deftest mm-touch-advice-installed ()
  (when (fboundp 'touch-screen-handle-point-up)
    (should (advice-member-p #'mm-touch--point-up-advice
                             'touch-screen-handle-point-up))))

(ert-deftest mm-touch-context-menu-adds-entries ()
  (let ((menu (mm-touch-context-menu (make-sparse-keymap) nil)))
    (should (lookup-key menu [mm-zoom-in]))))

(provide 'mm-touch-tests)
;;; mm-touch-tests.el ends here
