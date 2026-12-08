;;; mm-touch.el --- Mobilemacs: touch gestures -*- lexical-binding: t; -*-

;;; Commentary:

;; Emacs 30 already translates touch input (lisp/touch-screen.el):
;;
;;   tap         -> mouse-1, or mouse-2 on a link or button
;;   drag        -> scroll the window under the finger
;;   long-press  -> start a selection (`touch-screen-hold')
;;   pinch       -> text-scale the window (`touch-screen-pinch')
;;
;; This module tunes those defaults and adds the two gestures a phone
;; user expects and Emacs lacks:
;;
;; - Selection actions: lifting the finger after a long-press selection
;;   opens the context menu (Copy, Cut, Paste, ...), like a phone's text
;;   selection bubble.
;; - Swipes: a fast horizontal swipe goes to the previous or next buffer.
;;
;; Both are added by advising `touch-screen-handle-point-up', the one
;; place that sees the whole gesture when the finger lifts.  It is an
;; internal function, so the advice checks its arguments and does
;; nothing if they ever change shape.

;;; Code:

(require 'mm-core)
(require 'touch-screen nil t)
(require 'mouse)                        ; context-menu-mode

(defvar touch-screen-current-tool)
(defvar touch-screen-word-select)
(defvar touch-screen-extend-selection)
(defvar touch-screen-preview-select)
(defvar touch-screen-enable-hscroll)
(defvar touch-screen-precision-scroll)
(defvar touch-screen-delay)

;;; Built-in options

(setq touch-screen-word-select t         ; long-press selects a word
      touch-screen-extend-selection t    ; drag the ends of a selection
      touch-screen-preview-select t      ; show the line in the echo area
      touch-screen-delay 0.5
      ;; Lines wrap, so a sideways drag is a swipe, not a scroll.
      touch-screen-enable-hscroll nil)

(when (fboundp 'pixel-scroll-precision-mode)
  (setq touch-screen-precision-scroll t)
  (pixel-scroll-precision-mode 1))

;; A tap on a command button can ask a question with a dialog instead of
;; the minibuffer, which is easier to answer by touch.
(setq use-dialog-box t)

(context-menu-mode 1)

;;; Gesture options

(defcustom mm-touch-selection-menu t
  "Non-nil means show the context menu after a touch selection."
  :type 'boolean
  :group 'mobilemacs)

(defcustom mm-touch-swipe t
  "Non-nil means horizontal swipes switch buffers."
  :type 'boolean
  :group 'mobilemacs)

(defcustom mm-touch-swipe-min-fraction 0.3
  "A swipe must cross this fraction of the window's width."
  :type 'number
  :group 'mobilemacs)

(defcustom mm-touch-swipe-ratio 2.0
  "A swipe must move this many times farther sideways than vertically."
  :type 'number
  :group 'mobilemacs)

(defvar-local mm-touch-swipe-left-function #'next-buffer
  "Command run by a swipe to the left in this buffer.")

(defvar-local mm-touch-swipe-right-function #'previous-buffer
  "Command run by a swipe to the right in this buffer.")

;;; Gesture classification (pure, so it can be tested)

(defun mm-touch-swipe-direction (dx dy width)
  "Classify a finished drag as a swipe, or return nil.
DX and DY are the finger's total movement in pixels, positive to the
right and down.  WIDTH is the width of the window in pixels.  Return
`left' or `right' when the movement counts as a swipe."
  (when (and (> (abs dx) (* mm-touch-swipe-min-fraction width))
             (> (abs dx) (* mm-touch-swipe-ratio (abs dy))))
    (if (< dx 0) 'left 'right)))

(defun mm-touch--tool-movement (tool)
  "Return (WINDOW DX DY) for the touch TOOL, or nil if unknown.
TOOL is a `touch-screen-current-tool' list."
  (let ((window (nth 1 tool))
        (start (nth 4 tool))
        (last (nth 9 tool)))
    (when (and (windowp window) (consp last) (posnp start))
      (let ((start-xy (posn-x-y start)))
        (when (consp start-xy)
          (list window
                (- (car last) (car start-xy))
                (- (cdr last) (cdr start-xy))))))))

;;; Acting on a finished gesture

(defun mm-touch--run-swipe (window direction)
  "Run the swipe command for DIRECTION in WINDOW."
  (when (window-live-p window)
    (with-selected-window window
      (let ((command (if (eq direction 'left)
                         mm-touch-swipe-left-function
                       mm-touch-swipe-right-function)))
        (when (commandp command)
          (call-interactively command))))))

(defun mm-touch--show-selection-menu ()
  "Open the context menu for the active region at point."
  (when (and (region-active-p) (fboundp 'context-menu-open))
    (context-menu-open)))

(defun mm-touch--after-gesture (what tool canceled)
  "Act on a finished gesture of kind WHAT tracked by TOOL.
CANCELED is non-nil when the system took the gesture away."
  (unless canceled
    (pcase what
      ('scroll
       (when mm-touch-swipe
         (pcase-let ((`(,window ,dx ,dy) (mm-touch--tool-movement tool)))
           (when-let* ((window)
                       (direction (mm-touch-swipe-direction
                                   dx dy (window-pixel-width window))))
             ;; Leave the key translation that called us before
             ;; switching buffers.
             (run-at-time 0 nil #'mm-touch--run-swipe window direction)))))
      ((or 'held 'drag)
       (when mm-touch-selection-menu
         (run-at-time 0 nil #'mm-touch--show-selection-menu))))))

(defun mm-touch--point-up-advice (orig point prefix canceled &rest args)
  "Call ORIG with POINT, PREFIX, CANCELED and ARGS, then act on the gesture.
Around advice for `touch-screen-handle-point-up'."
  (let* ((tool (and (consp touch-screen-current-tool)
                    (copy-sequence touch-screen-current-tool)))
         (what (nth 3 tool)))
    (unwind-protect
        (apply orig point prefix canceled args)
      (when tool
        (with-demoted-errors "Mobilemacs gesture: %S"
          (mm-touch--after-gesture what tool canceled))))))

(when (fboundp 'touch-screen-handle-point-up)
  (advice-add 'touch-screen-handle-point-up :around
              #'mm-touch--point-up-advice))

;;; Context menu additions

(defun mm-touch-show-keyboard ()
  "Show the on-screen keyboard."
  (interactive)
  (frame-toggle-on-screen-keyboard (selected-frame) nil))

(defun mm-touch-hide-keyboard ()
  "Hide the on-screen keyboard."
  (interactive)
  (frame-toggle-on-screen-keyboard (selected-frame) t))

(defun mm-touch-context-menu (menu _click)
  "Add Mobilemacs entries to the context MENU."
  (define-key-after menu [mm-separator] menu-bar-separator)
  (define-key-after menu [mm-keyboard]
    '(menu-item "Show keyboard" mm-touch-show-keyboard
                :visible (not buffer-read-only)))
  (define-key-after menu [mm-zoom-in]
    '(menu-item "Larger text" text-scale-increase))
  (define-key-after menu [mm-zoom-out]
    '(menu-item "Smaller text" text-scale-decrease))
  menu)

(add-hook 'context-menu-functions #'mm-touch-context-menu 90)

(provide 'mm-touch)
;;; mm-touch.el ends here
