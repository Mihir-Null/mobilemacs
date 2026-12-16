;;; mm-keyboard.el --- Mobilemacs: on-screen keyboard, IME and key row -*- lexical-binding: t; -*-

;;; Commentary:

;; Two kinds of typing meet on a phone:
;;
;; - Prose.  Gboard, SwiftKey and other input methods edit the buffer
;;   directly through "text conversion", which is what makes swipe
;;   typing, autocorrect and voice input work.  Emacs enables it in
;;   every `text-mode' and `prog-mode' buffer; Mobilemacs leaves that on.
;;
;; - Commands.  Phone keyboards have no Ctrl, Meta, Esc, Tab or arrows.
;;   Emacs 30's `modifier-bar-mode' adds Ctrl/Shift/Meta buttons above
;;   the tool bar: tap Ctrl, then type x, and Emacs sees C-x.  This
;;   module keeps Ctrl and Meta, drops Shift/Alt/Super/Hyper, and adds
;;   Esc, Tab, arrow keys and a keyboard button to the same row.
;;
;; With a hardware keyboard attached, the key row is hidden.

;;; Code:

(require 'mm-core)
(require 'mm-icons)
(require 'tool-bar)

(declare-function android-detect-keyboard "androidfns.c")
(defvar touch-screen-display-keyboard)

(defcustom mm-keyboard-key-row nil
  "Whether to show the key row (modifier bar plus extra keys).
`auto' shows it on Android unless a hardware keyboard is attached."
  :type '(choice (const auto) (const t) (const nil))
  :group 'mobilemacs)

;;; Sending keys from buttons

(defun mm-keyboard-send (keys)
  "Make Emacs read KEYS (a `kbd' string) as if they were typed."
  (setq unread-command-events
        (append (listify-key-sequence (key-parse keys))
                unread-command-events)))

(defmacro mm-keyboard--define-sender (name keys doc)
  "Define command NAME that sends KEYS; DOC is its documentation."
  `(defun ,name ()
     ,doc
     (interactive)
     (mm-keyboard-send ,keys)))

(mm-keyboard--define-sender mm-key-esc "ESC" "Send Escape (also acts as Meta).")
(mm-keyboard--define-sender mm-key-tab "TAB" "Send Tab.")
(mm-keyboard--define-sender mm-key-left "<left>" "Send the left arrow.")
(mm-keyboard--define-sender mm-key-right "<right>" "Send the right arrow.")
(mm-keyboard--define-sender mm-key-up "<up>" "Send the up arrow.")
(mm-keyboard--define-sender mm-key-down "<down>" "Send the down arrow.")

(defun mm-keyboard-show ()
  "Show the on-screen keyboard for the selected frame."
  (interactive)
  (frame-toggle-on-screen-keyboard (selected-frame) nil))

;;; The key row

(defconst mm-keyboard-extra-keys
  ;; KEY  LABEL  FALLBACK-ICON  COMMAND  HELP
  '((mm-esc   "Esc"  "cancel"      mm-key-esc   "Escape, or Meta for the next key")
    (mm-tab   "Tab"  "right"       mm-key-tab   "Tab")
    (mm-left  "←"    "left-arrow"  mm-key-left  "Left")
    (mm-up    "↑"    "up-arrow"    mm-key-up    "Up")
    (mm-down  "↓"    "down-arrow"  mm-key-down  "Down")
    (mm-right "→"    "right-arrow" mm-key-right "Right")
    (mm-kbd   "Kbd"  "symbols"     mm-keyboard-show "Show the on-screen keyboard"))
  "Extra buttons appended to the modifier bar.")

(defconst mm-keyboard--modifier-labels
  ;; Shift is left out: every on-screen keyboard has one.
  '((control "Ctrl" "ctrl") (meta "Meta" "meta"))
  "Modifier buttons kept from `modifier-bar-mode', with badge labels.")

(defun mm-keyboard--item (key label icon command help)
  "Return a tool bar entry KEY with LABEL, ICON, COMMAND and HELP."
  `(,key menu-item ,label ,command
         :help ,help
         :image ,(mm-icon label icon)))

(defun mm-keyboard--modifier-item (modifier label icon)
  "Return the modifier-bar entry for MODIFIER drawn as LABEL or ICON.
The command is not used: `modifier-bar-mode' decodes these buttons
through `input-decode-map'."
  (let ((original (assq modifier secondary-tool-bar-map)))
    (when original
      (let ((item (copy-tree original)))
        (plist-put (nthcdr 4 item) :image (mm-icon label icon))
        item))))

(defun mm-keyboard-build-key-row ()
  "Rebuild `secondary-tool-bar-map' as Mobilemacs's key row.
Must run after `modifier-bar-mode' turns on, which resets the map."
  (when (bound-and-true-p modifier-bar-mode)
    (setq secondary-tool-bar-map
          `(keymap
            ,@(delq nil (mapcar (lambda (m) (apply #'mm-keyboard--modifier-item m))
                                mm-keyboard--modifier-labels))
            ,@(mapcar (lambda (k) (apply #'mm-keyboard--item k))
                      mm-keyboard-extra-keys)))
    (force-mode-line-update t)))

(add-hook 'modifier-bar-mode-hook #'mm-keyboard-build-key-row)
(add-hook 'enable-theme-functions (lambda (&rest _) (mm-keyboard-build-key-row)) 90)

(defun mm-keyboard-hardware-p ()
  "Return non-nil when a hardware keyboard is attached (Android only)."
  (and (fboundp 'android-detect-keyboard)
       (android-detect-keyboard)))

(defun mm-keyboard-key-row-wanted-p ()
  "Return non-nil when the key row should be shown now."
  (pcase mm-keyboard-key-row
    ('auto (and (mm-android-p) (not (mm-keyboard-hardware-p))))
    (value value)))

(defun mm-keyboard-update-key-row (&rest _)
  "Show or hide the key row according to `mm-keyboard-key-row'."
  (when (fboundp 'modifier-bar-mode)
    (let ((want (mm-keyboard-key-row-wanted-p)))
      (unless (eq (and want t) (and (bound-and-true-p modifier-bar-mode) t))
        (modifier-bar-mode (if want 1 -1))))))

(defun mm-keyboard-toggle-key-row ()
  "Show or hide the key row for this session."
  (interactive)
  (setq mm-keyboard-key-row (not (bound-and-true-p modifier-bar-mode)))
  (tool-bar-mode (if mm-keyboard-key-row 1 -1))
  (mm-keyboard-update-key-row))

(add-hook 'window-setup-hook #'mm-keyboard-update-key-row)
;; A keyboard may be plugged in or removed while Emacs runs.
(add-function :after after-focus-change-function #'mm-keyboard-update-key-row)

;;; Input methods

;; Keep the keyboard away in read-only buffers: tapping a note to read it
;; should not cover half the screen.
(setq touch-screen-display-keyboard nil)

(provide 'mm-keyboard)
;;; mm-keyboard.el ends here
