;;; mm-sidebar.el --- Mobilemacs: a file and buffer drawer -*- lexical-binding: t; -*-

;;; Commentary:

;; A drawer on the left, built from plain Dired and Buffer Menu in a side
;; window, so it needs no package.  Its header line has three buttons:
;;
;;   [✕] [Files] [Buffers] [↑]
;;
;; In Files, tapping a directory opens it in the drawer and tapping a
;; file opens it in the main window; ↑ goes to the parent directory.  In
;; Buffers, tapping a row shows that buffer.  On a narrow (portrait)
;; screen the drawer closes itself after you pick something, like a
;; phone's navigation drawer; on a wide screen it stays open.

;;; Code:

(require 'mm-core)
(require 'mm-toolbar)
(require 'dired)
(require 'project)

(defcustom mm-sidebar-width '(0.65 . 0.3)
  "Width of the drawer as (NARROW . WIDE) fractions of the frame.
NARROW applies below `mm-sidebar-wide-columns', WIDE above it."
  :type '(cons number number)
  :group 'mobilemacs)

(defcustom mm-sidebar-wide-columns 100
  "Frames at least this many columns wide keep the drawer open."
  :type 'integer
  :group 'mobilemacs)

(defcustom mm-sidebar-project-root t
  "Non-nil means the drawer opens at the current project's root."
  :type 'boolean
  :group 'mobilemacs)

(defvar mm-touch-swipe-left-function)
(defvar mm-touch-swipe-right-function)

(defvar mm-sidebar--view 'files
  "What the drawer shows: `files' or `buffers'.")

(defvar mm-sidebar--directory nil
  "Directory shown in the Files view.")

;;; Window management

(defun mm-sidebar-window ()
  "Return the drawer's window, or nil."
  (seq-find (lambda (w) (window-parameter w 'mm-sidebar))
            (window-list nil 'nomini)))

(defun mm-sidebar--main-window ()
  "Return the window where picked files open."
  (or (seq-find (lambda (w) (not (window-parameter w 'mm-sidebar)))
                (window-list nil 'nomini))
      (selected-window)))

(defun mm-sidebar--narrow-p ()
  "Return non-nil when the frame is too narrow to keep the drawer open."
  (< (frame-width) mm-sidebar-wide-columns))

(defun mm-sidebar--show (buffer)
  "Show BUFFER in the drawer window and select it."
  (let ((window (display-buffer-in-side-window
                 buffer
                 `((side . left) (slot . 0)
                   (window-width . ,(if (mm-sidebar--narrow-p)
                                        (car mm-sidebar-width)
                                      (cdr mm-sidebar-width)))
                   (preserve-size . (t . nil))
                   (window-parameters . ((mm-sidebar . t)
                                         (no-delete-other-windows . t)))))))
    (set-window-dedicated-p window t)
    (select-window window)
    window))

(defun mm-sidebar-close ()
  "Close the drawer."
  (interactive)
  (when-let* ((window (mm-sidebar-window)))
    (delete-window window)))

(defun mm-sidebar--after-pick ()
  "Close the drawer after a pick on a narrow screen."
  (when (mm-sidebar--narrow-p) (mm-sidebar-close)))

;;; Header line

(defun mm-sidebar--tab (label view)
  "Return a header line button LABEL that switches to VIEW."
  (propertize (format " %s " label)
              'face (if (eq view mm-sidebar--view)
                        '(:inherit mode-line-emphasis :weight bold :underline t)
                      'mode-line-inactive)
              'mouse-face 'mode-line-highlight
              'local-map (make-mode-line-mouse-map
                          'mouse-1 (lambda () (interactive)
                                     (setq mm-sidebar--view view)
                                     (mm-sidebar-refresh)))))

(defun mm-sidebar--header ()
  "Header line of the drawer."
  (concat (propertize " ✕ "
                      'help-echo "Close the drawer"
                      'mouse-face 'mode-line-highlight
                      'local-map (make-mode-line-mouse-map 'mouse-1 #'mm-sidebar-close))
          (mm-sidebar--tab "Files" 'files)
          (mm-sidebar--tab "Buffers" 'buffers)
          (if (eq mm-sidebar--view 'files)
              (propertize " ↑ "
                          'help-echo "Parent directory"
                          'mouse-face 'mode-line-highlight
                          'local-map (make-mode-line-mouse-map 'mouse-1 #'mm-sidebar-up))
            "")))

;;; Files view

(defvar-keymap mm-sidebar-files-map
  :doc "Keys of the drawer's Files view."
  "<mouse-2>" #'mm-sidebar-open-at-mouse
  "<mouse-1>" #'mm-sidebar-open-at-mouse
  "RET" #'mm-sidebar-open
  "^" #'mm-sidebar-up
  "q" #'mm-sidebar-close)

(define-minor-mode mm-sidebar-files-mode
  "Dired as the drawer's Files view."
  :keymap mm-sidebar-files-map
  (when mm-sidebar-files-mode
    (dired-hide-details-mode 1)
    (setq-local header-line-format '(:eval (mm-sidebar--header))
                mode-line-format nil
                truncate-lines t
                mm-touch-swipe-left-function #'mm-sidebar-close
                mm-touch-swipe-right-function #'mm-sidebar-up)))

(defun mm-sidebar--files-buffer (directory)
  "Return a Dired buffer of DIRECTORY set up as the drawer."
  ;; -A: no "." and ".." lines; the header's ↑ goes up instead.
  (let ((buffer (dired-noselect directory "-lA")))
    (with-current-buffer buffer
      (mm-sidebar-files-mode 1))
    buffer))

(defun mm-sidebar-open ()
  "Open the file or directory at point."
  (interactive)
  (let ((file (dired-get-file-for-visit)))
    (if (file-directory-p file)
        (progn (setq mm-sidebar--directory (file-name-as-directory file))
               (mm-sidebar-refresh))
      (select-window (mm-sidebar--main-window))
      (find-file file)
      (mm-sidebar--after-pick))))

(defun mm-sidebar-open-at-mouse (event)
  "Open the file or directory tapped in EVENT."
  (interactive "e")
  (let ((posn (event-end event)))
    (with-selected-window (posn-window posn)
      (goto-char (posn-point posn))
      (when (dired-get-filename nil t)
        (mm-sidebar-open)))))

(defun mm-sidebar-up ()
  "Show the parent directory."
  (interactive)
  (let ((parent (file-name-directory (directory-file-name mm-sidebar--directory))))
    (when parent
      (setq mm-sidebar--directory parent)
      (mm-sidebar-refresh))))

;;; Buffers view

(defvar-keymap mm-sidebar-buffers-mode-map
  :doc "Keys of the drawer's Buffers view."
  :parent special-mode-map
  "<mouse-2>" #'mm-sidebar-show-buffer-at-mouse
  "<mouse-1>" #'mm-sidebar-show-buffer-at-mouse
  "RET" #'mm-sidebar-show-buffer
  "q" #'mm-sidebar-close)

(define-derived-mode mm-sidebar-buffers-mode special-mode "Buffers"
  "The drawer's Buffers view: one tappable line per buffer."
  (setq-local header-line-format '(:eval (mm-sidebar--header))
              mode-line-format nil
              truncate-lines t
              cursor-type nil))

(defun mm-sidebar--interesting-buffers ()
  "Buffers worth listing: files first, then other non-internal buffers."
  (let ((buffers (seq-remove (lambda (b)
                               (or (string-prefix-p " " (buffer-name b))
                                   (with-current-buffer b
                                     (derived-mode-p 'mm-sidebar-buffers-mode))))
                             (buffer-list))))
    (append (seq-filter #'buffer-file-name buffers)
            (seq-remove #'buffer-file-name buffers))))

(defun mm-sidebar--buffers-buffer ()
  "Return the drawer's buffer list, freshly drawn."
  (let ((buffer (get-buffer-create "*mm-buffers*")))
    (with-current-buffer buffer
      (unless (derived-mode-p 'mm-sidebar-buffers-mode)
        (mm-sidebar-buffers-mode))
      (let ((inhibit-read-only t))
        (erase-buffer)
        (dolist (b (mm-sidebar--interesting-buffers))
          (insert (propertize (concat (if (buffer-modified-p b) "● " "  ")
                                      (buffer-name b))
                              'mm-buffer b
                              'mouse-face 'highlight
                              'help-echo (or (buffer-file-name b) (buffer-name b)))
                  "\n"))
        (goto-char (point-min))))
    buffer))

(defun mm-sidebar-show-buffer ()
  "Show the buffer on the current line in the main window."
  (interactive)
  (when-let* ((buffer (get-text-property (point) 'mm-buffer)))
    (when (buffer-live-p buffer)
      (select-window (mm-sidebar--main-window))
      (switch-to-buffer buffer)
      (mm-sidebar--after-pick))))

(defun mm-sidebar-show-buffer-at-mouse (event)
  "Show the buffer tapped in EVENT."
  (interactive "e")
  (let ((posn (event-end event)))
    (with-selected-window (posn-window posn)
      (goto-char (posn-point posn))
      (mm-sidebar-show-buffer))))

;;; Entry points

(defun mm-sidebar--default-directory ()
  "Directory the Files view starts in: the project root, if any."
  (if-let* ((project (and mm-sidebar-project-root (project-current))))
      (project-root project)
    default-directory))

(defun mm-sidebar-refresh ()
  "Redraw the drawer with the current view."
  (interactive)
  (mm-sidebar--show
   (pcase mm-sidebar--view
     ('buffers (mm-sidebar--buffers-buffer))
     (_ (mm-sidebar--files-buffer
         (or mm-sidebar--directory
             (setq mm-sidebar--directory (mm-sidebar--default-directory))))))))

(defun mm-sidebar-toggle ()
  "Open or close the drawer."
  (interactive)
  (if (mm-sidebar-window)
      (mm-sidebar-close)
    (setq mm-sidebar--directory (mm-sidebar--default-directory))
    (mm-sidebar-refresh)))

(mm-toolbar-add 25 'mm-sidebar "Files" "diropen" #'mm-sidebar-toggle
                "Open the file and buffer drawer")

(declare-function mm-home-add "mm-home")
(with-eval-after-load 'mm-home
  (mm-home-add "Start" "Drawer" #'mm-sidebar-toggle))

(provide 'mm-sidebar)
;;; mm-sidebar.el ends here
