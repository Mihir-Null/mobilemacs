;;; mm-icons.el --- Mobilemacs: tool bar button images -*- lexical-binding: t; -*-

;;; Commentary:

;; Tool bar buttons need images.  When Emacs can draw SVG, every button is
;; a rounded badge with a short text label ("Save", "Esc", "←"), drawn
;; at the size of the default font, so it stays readable and large
;; enough to tap on any screen density.  Without SVG, each button falls
;; back to one of the icons shipped in Emacs's etc/images.
;;
;; `mm-icon' returns an *expression*, because the :image property of a
;; tool bar item is evaluated at each redisplay.  The images themselves
;; are cached, keyed on label, size and colours, so a theme or text-size
;; change redraws them once.

;;; Code:

(require 'mm-core)
(require 'svg nil t)
(require 'tool-bar)

(defcustom mm-icon-scale 1.6
  "Badge height as a multiple of the default font's line height."
  :type 'number
  :group 'mobilemacs)

(defcustom mm-icon-row-units 13.0
  "Width of the widest button row, in multiples of the badge height.
Badges shrink so that a row this wide fits the frame without wrapping."
  :type 'number
  :group 'mobilemacs)

(defcustom mm-icon-use-svg t
  "Non-nil means draw text badges when SVG is available."
  :type 'boolean
  :group 'mobilemacs)

(defvar mm-icon--cache (make-hash-table :test #'equal)
  "Cache of badge images, keyed on (LABEL HEIGHT FG BG).")

(defun mm-icon-svg-p ()
  "Return non-nil when badges can be drawn as SVG."
  (and mm-icon-use-svg
       (featurep 'svg)
       (display-graphic-p)
       (image-type-available-p 'svg)))

(defun mm-icon--colors ()
  "Return (FOREGROUND BACKGROUND BORDER) colours for badges."
  (let ((fg (face-foreground 'tool-bar nil 'default))
        (bg (face-background 'tool-bar nil 'default)))
    (list (or fg (face-foreground 'default) "black")
          (or bg (face-background 'default) "white")
          (or (face-foreground 'shadow nil 'default) "gray50"))))

(defun mm-icon--badge (label)
  "Return an SVG image showing LABEL in a rounded box."
  (let* ((line (max 16 (frame-char-height)))
         (height (round (min (* mm-icon-scale line)
                             (/ (frame-pixel-width) mm-icon-row-units))))
         (font-size (round (* 0.5 height)))
         (colors (mm-icon--colors))
         (key (list label height colors)))
    (or (gethash key mm-icon--cache)
        (puthash
         key
;; The size already follows the font; `:scale 1.0' stops
         ;; `image-scaling-factor' from enlarging it a second time.
         (let* ((char-w (* 0.56 font-size))
                ;; One-glyph labels (arrows) get a square button.
                (width (max height (round (+ (* char-w (string-width label))
                                             (* 0.7 font-size)))))
                (svg (svg-create width height)))
           (svg-rectangle svg 2 2 (- width 4) (- height 4)
                          :rx (round (* 0.22 height))
                          :fill (nth 1 colors)
                          :stroke (nth 2 colors)
                          :stroke-width 1.5)
           (svg-text svg label
                     :x (/ width 2.0) :y (/ height 2.0)
                     :text-anchor "middle"
                     :dominant-baseline "central"
                     :font-size font-size
                     :font-weight "600"
                     :font-family "sans-serif"
                     :fill (nth 0 colors))
           (svg-image svg :ascent 'center :scale 1.0))
         mm-icon--cache))))

(defun mm-icon-image (label fallback)
  "Return an image for a button labelled LABEL.
FALLBACK names an icon in Emacs's etc/images, used without SVG."
  (if (mm-icon-svg-p)
      (mm-icon--badge label)
    (eval (tool-bar--image-expression fallback) t)))

(defun mm-icon (label fallback)
  "Return a tool bar :image expression for LABEL with FALLBACK icon."
  `(mm-icon-image ,label ,fallback))

(defun mm-icon-clear-cache (&rest _)
  "Forget cached badges, so they are redrawn in the current colours."
  (clrhash mm-icon--cache))

(add-hook 'enable-theme-functions #'mm-icon-clear-cache)

;; Badges carry their own border: no relief, little margin between them.
(setq tool-bar-button-relief 0
      tool-bar-button-margin 3)

(provide 'mm-icons)
;;; mm-icons.el ends here
