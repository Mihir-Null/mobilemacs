;;; mm-gesture-tests.el --- Touch gestures fed through touch-screen.el -*- lexical-binding: t; -*-

;;; Commentary:

;; Each test builds touchscreen-begin/update/end events at pixel
;; positions in the selected window and hands them to
;; `touch-screen-handle-touch', which is what Emacs does with real touch
;; input.  The function answers by throwing the translated event
;; (mouse-1, touchscreen-scroll, touchscreen-hold, ...), or nothing.

;;; Code:

(require 'ert)
(require 'touch-screen)
(require 'mm-touch)

(defun mm-gesture--posn (x y)
  "Position at pixel X, Y of the selected window."
  (posn-at-x-y x y (selected-window)))

(defun mm-gesture--feed (type x y)
  "Feed a touch event TYPE at X, Y; return the event it translates to."
  (let ((event (if (eq type 'touchscreen-update)
                   (list type (list (cons 0 (mm-gesture--posn x y))))
                 (list type (cons 0 (mm-gesture--posn x y))))))
    (catch 'input-event
      (touch-screen-handle-touch event nil)
      nil)))

(defmacro mm-gesture--in-buffer (text &rest body)
  "Run BODY in a fresh buffer holding TEXT, shown alone in the frame."
  (declare (indent 1))
  `(let ((buffer (generate-new-buffer "gesture")))
     (save-window-excursion
       (delete-other-windows)
       (switch-to-buffer buffer)
       (insert ,text)
       (goto-char (point-min))
       (redisplay t)
       (unwind-protect (progn ,@body)
         (setq touch-screen-current-tool nil)
         (kill-buffer buffer)))))

(ert-deftest mm-gesture-tap-is-mouse-1 ()
  (mm-gesture--in-buffer "hello world\n"
    (should-not (mm-gesture--feed 'touchscreen-begin 40 10))
    (should (eq (car-safe (mm-gesture--feed 'touchscreen-end 40 10)) 'mouse-1))))

(ert-deftest mm-gesture-swipe-left-runs-next-buffer ()
  (let ((ran nil))
    (mm-gesture--in-buffer (make-string 400 ?x)
      (setq-local mm-touch-swipe-left-function
                  (lambda () (interactive) (setq ran 'left)))
      (let ((width (window-body-width nil t)))
        (mm-gesture--feed 'touchscreen-begin (- width 20) 20)
        (should (eq (car-safe (mm-gesture--feed 'touchscreen-update 30 24))
                    'touchscreen-scroll))
        (mm-gesture--feed 'touchscreen-end 30 24)
        ;; The swipe runs from a timer, outside the key translation.
        (sit-for 0.05)
        (should (eq ran 'left))))))

(ert-deftest mm-gesture-vertical-drag-is-not-a-swipe ()
  (let ((ran nil))
    (mm-gesture--in-buffer (mapconcat #'number-to-string (number-sequence 1 200) "\n")
      (setq-local mm-touch-swipe-left-function (lambda () (interactive) (setq ran t))
                  mm-touch-swipe-right-function (lambda () (interactive) (setq ran t)))
      (mm-gesture--feed 'touchscreen-begin 100 300)
      (mm-gesture--feed 'touchscreen-update 110 40)
      (mm-gesture--feed 'touchscreen-end 110 40)
      (sit-for 0.05)
      (should-not ran))))

(ert-deftest mm-gesture-long-press-selects-then-opens-menu ()
  (let ((menu-opened nil))
    (cl-letf (((symbol-function 'context-menu-open)
               (lambda () (interactive) (setq menu-opened (region-active-p)))))
      (mm-gesture--in-buffer "select this word please\n"
        (mm-gesture--feed 'touchscreen-begin 100 10)
        (cancel-timer touch-screen-current-timer)
        ;; What the long-press timer does after `touch-screen-delay'.
        (let ((hold (catch 'input-event (touch-screen-handle-timeout t))))
          (should (eq (car hold) 'touchscreen-hold))
          (touch-screen-hold hold))
        (should (region-active-p))
        (mm-gesture--feed 'touchscreen-end 100 10)
        (sit-for 0.05)
        (should menu-opened)))))

(ert-deftest mm-gesture-header-action ()
  (mm-gesture--in-buffer "tap the header"
    (let (called)
      (setq-local header-line-format
                  (mm-library--button "Explain" (lambda () (interactive) (setq called t))))
      (redisplay t)
      (let* ((pos (posn-at-x-y 16 6 (selected-window)))
             (string (posn-string pos))
             (map (get-text-property (cdr string) 'local-map (car string))))
        (should (eq (posn-area pos) 'header-line))
        (catch 'input-event
          (touch-screen-handle-touch (list 'touchscreen-begin (cons 0 pos)) 'header-line))
        (let ((mouse (catch 'input-event
                       (touch-screen-handle-touch (list 'touchscreen-end (cons 0 pos))
                                                  'header-line))))
          (funcall (lookup-key map (vector 'header-line (car mouse))) mouse)
          (should called))))))

(ert-deftest mm-gesture-bottom-bar-uses-all-four-quarters ()
  (mm-gesture--in-buffer "Panels"
    (setq-local mm-ui-tab 'home)
    (force-mode-line-update)
    (redisplay t)
    (let ((w (window-pixel-width))
          (y (- (window-pixel-height) (/ (window-mode-line-height) 2))))
      (cl-loop for action in '(mm-home mm-library mm-projects mm-notes-panel)
               for x in '(1 3 5 7)
               for pos = (mm-gesture--posn (/ (* x w) 8) y)
               for str = (posn-string pos)
               for map = (and str (get-text-property (cdr str) 'local-map (car str)))
               do (should (eq (posn-area pos) 'mode-line))
               (catch 'input-event
                 (touch-screen-handle-touch (list 'touchscreen-begin (cons 0 pos)) 'mode-line))
               (let ((event (catch 'input-event
                              (touch-screen-handle-touch (list 'touchscreen-end (cons 0 pos))
                                                         'mode-line))))
                 (should (memq (car event) '(mouse-1 mouse-2)))
                 (should (eq action (lookup-key map (vector 'mode-line (car event))))))))))

(provide 'mm-gesture-tests)
;;; mm-gesture-tests.el ends here
