;;; mm-review-agent-tests.el --- Tests for completion, review and agent -*- lexical-binding: t; -*-

;;; Code:

(require 'ert)
(require 'cl-lib)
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
    (should (lookup-key menu [mm-agent-review]))
    (should (lookup-key menu [mm-agent-explain]))
    (should (lookup-key menu [mm-agent-pair]))))

(ert-deftest mm-agent-uses-smallest-relevant-context ()
  (with-temp-buffer
    (org-mode)
    (insert "* Start\nIntro\n** Detail\n#+begin_src python\nprint(1)\n#+end_src\n* Other\n")
    (goto-char (point-min))
    (search-forward "Intro")
    (should (equal (mm-agent--context) "* Start\nIntro\n"))
    (search-forward "print")
    (should (equal (mm-agent--context) "#+begin_src python\nprint(1)\n#+end_src\n"))
    (should (equal (mm-agent--context t) (buffer-string)))
    (let ((transient-mark-mode t))
      (push-mark (- (point) 5) t t)
      (should (equal (mm-agent--context) "print")))))

(ert-deftest mm-agent-avoids-home-and-empty-content ()
  (with-temp-buffer
    (should-error (mm-agent-explain) :type 'user-error)
    (mm-home-mode)
    (should-error (mm-agent-pair) :type 'user-error)
    (should-error (mm-agent--context t) :type 'user-error)))

(ert-deftest mm-agent-pair-stays-local-until-explicit-action ()
  (let (copied shared sent loaded)
    (cl-letf (((symbol-function 'mm-agent--gptel-p) (lambda () (setq loaded t)))
              ((symbol-function 'gptel-mode) #'ignore)
              ((symbol-function 'gptel-send)
               (lambda () (setq sent (buffer-substring (point-min) (point)))))
              ((symbol-function 'kill-new) (lambda (s) (setq copied s)))
              ((symbol-function 'android-browse-url-internal)
               (lambda (s share) (setq shared (and share s)))))
      (save-window-excursion
        (with-temp-buffer
          (insert "original code")
          (setq buffer-read-only t)
          (let ((draft (mm-agent-pair)))
            (unwind-protect
                (with-current-buffer draft
                  (should-not buffer-read-only)
                  (should (equal (mapcar #'car mm-mode-line-buttons)
                                 '("Copy" "Share" "Send")))
                  (insert "simplify")
                  (should (string-match-p "Goal: simplify" (buffer-string)))
                  (should (string-suffix-p "original code" (buffer-string)))
                  (should-not (or copied shared loaded sent))
                  (mm-agent-share)
                  (mm-agent-copy)
                  (should (equal copied (buffer-string)))
                  (should (equal shared copied))
                  (should-not (or loaded sent))
                  (mm-agent-send)
                  (should loaded)
                  (should (equal sent copied)))
              (kill-buffer draft))))))))

(ert-deftest mm-agent-diff-rejects-failure-and-no-changes ()
  (with-temp-buffer
    (let (draft)
      (cl-letf (((symbol-function 'mm-program-p) (lambda (_) t))
                ((symbol-function 'mm-agent--draft)
                 (lambda (_action _instruction text) (setq draft text))))
        (cl-letf (((symbol-function 'process-file) (lambda (&rest _) (insert "error") 1)))
          (should-error (mm-agent-review-diff) :type 'user-error))
        (cl-letf (((symbol-function 'process-file) (lambda (&rest _) 0)))
          (should-error (mm-agent-review-diff) :type 'user-error))
        (should-not draft)
        (cl-letf (((symbol-function 'process-file) (lambda (&rest _) (insert "+line") 0)))
          (mm-agent-review-diff)
          (should (equal draft "+line")))))))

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
