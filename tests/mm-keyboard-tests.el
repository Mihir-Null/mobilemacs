;;; mm-keyboard-tests.el --- Tests for mm-keyboard and mm-icons -*- lexical-binding: t; -*-

;;; Code:

(require 'ert)
(require 'mm-keyboard)

(ert-deftest mm-keyboard-send-queues-keys ()
  (let ((unread-command-events nil))
    (mm-keyboard-send "TAB")
    (should (equal unread-command-events '(9)))
    (mm-keyboard-send "<left>")
    (should (equal unread-command-events '(left 9)))))

(ert-deftest mm-keyboard-key-row-replaces-modifier-bar ()
  (let ((secondary-tool-bar-map secondary-tool-bar-map))
    (unwind-protect
        (progn
          (modifier-bar-mode 1)
          (should (assq 'control secondary-tool-bar-map))
          (should (assq 'meta secondary-tool-bar-map))
          (should (assq 'mm-esc secondary-tool-bar-map))
          (should (assq 'mm-kbd secondary-tool-bar-map))
          (should-not (assq 'hyper secondary-tool-bar-map))
          ;; The modifier entries keep their decoding but get our image.
          (should (equal (plist-get (nthcdr 4 (assq 'control secondary-tool-bar-map))
                                    :image)
                         (mm-icon "Ctrl" "ctrl"))))
      (modifier-bar-mode -1))))

(ert-deftest mm-keyboard-key-row-auto-off-on-desktop ()
  (let ((mm-keyboard-key-row 'auto)
        (system-type 'gnu/linux))
    (should-not (mm-keyboard-key-row-wanted-p))))

(ert-deftest mm-icon-image-falls-back-without-svg ()
  (skip-unless (image-type-available-p 'xpm))
  (let ((mm-icon-use-svg nil))
    (should (eq (car (mm-icon-image "Save" "save")) 'image))))

(provide 'mm-keyboard-tests)
;;; mm-keyboard-tests.el ends here
