;;; mm-review-agent-tests.el --- Tests for completion, review and agent -*- lexical-binding: t; -*-

;;; Code:

(require 'ert)
(require 'mm-completion)
(require 'mm-review)
(require 'mm-agent)

(ert-deftest mm-completion-has-a-vertical-ui ()
  (should (or (bound-and-true-p vertico-mode)
              (bound-and-true-p fido-vertical-mode))))

(ert-deftest mm-review-home-actions-registered ()
  (should (seq-find (lambda (a) (equal (nth 1 a) "Git status")) mm-home-actions))
  (should (seq-find (lambda (a) (equal (nth 1 a) "Agent review")) mm-home-actions)))

(ert-deftest mm-agent-context-menu-entry ()
  (let ((menu (mm-agent-context-menu (make-sparse-keymap) nil)))
    (should (lookup-key menu [mm-agent-review]))))

(ert-deftest mm-agent-gptel-configures-claude ()
  (skip-unless (locate-library "gptel"))
  (let ((mm-agent--configured nil))
    (should (mm-agent--gptel-p))
    (should (eq gptel-model mm-agent-model))))

(ert-deftest mm-review-tap-command-is-touch-set-point ()
  (when (boundp 'touch-screen-set-point-commands)
    (should (memq #'mm-review-tap touch-screen-set-point-commands))))

(provide 'mm-review-agent-tests)
;;; mm-review-agent-tests.el ends here
