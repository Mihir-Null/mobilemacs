;;; mm-agent.el --- Mobilemacs: ask and review with an LLM agent -*- lexical-binding: t; -*-

;;; Commentary:

;; Explain, pair and review create editable local drafts.  Inspect the
;; exact text before copying, sharing via Android or sending with gptel.
;; The optional agent-shell command starts a separate ACP session.
;;
;; API keys are never stored here.  gptel reads them from auth-source:
;; put a line like this in ~/.authinfo (or ~/.authinfo.gpg):
;;
;;   machine api.anthropic.com login apikey password YOUR-KEY

;;; Code:

(require 'mm-core)
(require 'mm-platform)
(require 'mm-modeline)

(declare-function android-browse-url-internal "androidselect.c")
(declare-function org-back-to-heading "org")
(declare-function org-before-first-heading-p "org")
(declare-function org-element-at-point "org-element")
(declare-function org-element-property "org-element")
(declare-function org-element-type "org-element")
(declare-function outline-next-heading "outline")

(declare-function gptel "gptel")
(declare-function gptel-send "gptel")
(declare-function gptel-mode "gptel")
(declare-function gptel-menu "gptel-transient")
(declare-function gptel-make-anthropic "gptel-anthropic")
(declare-function gptel-api-key-from-auth-source "gptel")
(declare-function agent-shell-anthropic-start-claude-code "agent-shell-anthropic")
(declare-function mm-home-add "mm-home")
(defvar gptel-backend)
(defvar gptel-model)
(defvar gptel-default-mode)

(defcustom mm-agent-model 'claude-sonnet-5-5
  "Model used by gptel."
  :type 'symbol
  :group 'mobilemacs)

(defcustom mm-agent-review-prompt
  "Review the following %s. Point out bugs, unclear parts and risky changes first, then smaller suggestions. Be concise; quote the lines you mean."
  "Instruction sent with a review request; %s is what is reviewed."
  :type 'string
  :group 'mobilemacs)

(defvar mm-agent--configured nil
  "Non-nil once gptel was set up by Mobilemacs.")

(defun mm-agent--gptel-p ()
  "Load and configure gptel, installing it on first use."
  (mm-package gptel
    (require 'gptel-anthropic)
    (unless mm-agent--configured
      (setq mm-agent--configured t)
      (setq gptel-backend (gptel-make-anthropic "Claude"
                            :stream t
                            :key #'gptel-api-key-from-auth-source)
            gptel-model mm-agent-model
            gptel-default-mode 'org-mode))))

(defun mm-agent-chat ()
  "Open the agent chat buffer."
  (interactive)
  (unless (mm-agent--gptel-p) (user-error "gptel is not available"))
  (call-interactively #'gptel))

(defun mm-agent-menu ()
  "Open gptel's menu: model, context, where the answer goes."
  (interactive)
  (unless (mm-agent--gptel-p) (user-error "gptel is not available"))
  (gptel-menu))

(defun mm-agent--context (&optional whole)
  "Return the selection, current Org source block or section, or buffer.
With WHOLE, use the entire buffer when there is no selection."
  (when (derived-mode-p 'mm-home-mode)
    (user-error "Open a note or file first"))
  (cond
   ((use-region-p)
    (buffer-substring-no-properties (region-beginning) (region-end)))
   ((and (not whole) (derived-mode-p 'org-mode))
    (save-excursion
      (let ((element (org-element-at-point)))
        (if (eq (org-element-type element) 'src-block)
            (buffer-substring-no-properties
             (org-element-property :begin element) (org-element-property :end element))
          (if (org-before-first-heading-p)
              (goto-char (point-min))
            (org-back-to-heading t))
          (let ((beg (point)))
            (outline-next-heading)
            (buffer-substring-no-properties beg (point)))))))
   (t (buffer-substring-no-properties (point-min) (point-max)))))

(defun mm-agent-copy ()
  "Copy the edited draft for pasting into another app."
  (interactive)
  (kill-new (buffer-substring-no-properties (point-min) (point-max)))
  (message "Draft copied"))

(defun mm-agent-share ()
  "Open the Android share sheet with the edited draft."
  (interactive)
  (unless (fboundp 'android-browse-url-internal)
    (user-error "Use Copy on this device"))
  (android-browse-url-internal
   (buffer-substring-no-properties (point-min) (point-max)) t))

(defun mm-agent-send ()
  "Send the edited draft through gptel, then continue in the same buffer."
  (interactive)
  (unless (mm-agent--gptel-p) (user-error "gptel is not available"))
  ;; By default gptel sends only the active region or text up to point.
  (deactivate-mark)
  (goto-char (point-max))
  (unless (bound-and-true-p gptel-mode) (gptel-mode 1))
  (gptel-send))

(defun mm-agent--draft (action instruction text)
  "Open editable TEXT with INSTRUCTION for ACTION, without sending anything."
  (when (string-blank-p text)
    (user-error "No content here.  Select text or open a note first"))
  (let ((draft (generate-new-buffer (format "*%s*" action))))
    (with-current-buffer draft
      ;; Show all source text, including any hidden Org drawers.
      (text-mode)
      (setq-local mode-name "Ask")
      (insert instruction "\n\n" text)
      (goto-char (point-min))
      (end-of-line)
      (mm-mode-line-add-button "Copy" #'mm-agent-copy "Copy this draft")
      (when (fboundp 'android-browse-url-internal)
        (mm-mode-line-add-button "Share" #'mm-agent-share "Share with another app"))
      (mm-mode-line-add-button "Send" #'mm-agent-send "Send this draft with gptel"))
    (pop-to-buffer-same-window draft)))

(defun mm-agent-explain ()
  "Draft an explanation request for the selection, Org context or buffer."
  (interactive)
  (mm-agent--draft
   "Explain" "Explain the intuition first, then work through a small example."
   (mm-agent--context)))

(defun mm-agent-pair ()
  "Draft a pair programming request.  Type the goal on the first line."
  (interactive)
  (mm-agent--draft
   "Pair" "Goal: \nPropose a small change, explain it and show how to test it."
   (mm-agent--context)))

(defun mm-agent-review-region-or-buffer ()
  "Draft a review of the selection or buffer.  Pick a file from Home."
  (interactive)
  (when (derived-mode-p 'mm-home-mode)
    (find-file (read-file-name "Review file: " nil nil t)))
  (mm-agent--draft
   "Review" (format mm-agent-review-prompt (if (use-region-p) "selection" "file"))
   (mm-agent--context t)))

(defun mm-agent-review-diff ()
  "Draft a review of tracked changes against HEAD.  Pick a project from Home."
  (interactive)
  (unless (mm-program-p "git") (user-error "git is not available"))
  (let* ((default-directory (if (derived-mode-p 'mm-home-mode)
                                (read-directory-name "Review repository: " nil nil t)
                              default-directory))
         (diff (with-temp-buffer
                 (unless (equal 0 (process-file "git" nil '(t nil) nil
                                                "diff" "--no-ext-diff" "--no-color"
                                                "HEAD" "--"))
                   (user-error "Cannot read Git diff.  Check the repo and HEAD"))
                 (buffer-string))))
    (when (string-empty-p diff) (user-error "No tracked changes against HEAD"))
    (mm-agent--draft "Review diff" (format mm-agent-review-prompt "diff") diff)))

(defun mm-agent-shell ()
  "Start a Claude Code session through agent-shell (needs Termux Node)."
  (interactive)
  (unless (mm-program-p "node")
    (user-error "agent-shell needs Node.js from Termux: pkg install nodejs"))
  (unless (mm-program-p "claude-agent-acp")
    (user-error "Install the claude-agent-acp adapter in Termux first"))
  (unless (mm-package agent-shell)
    (user-error "agent-shell could not be installed"))
  (agent-shell-anthropic-start-claude-code))

;;; Touch entry points

(defun mm-agent-context-menu (menu _click)
  "Add local draft actions to the context MENU."
  (unless (derived-mode-p 'mm-home-mode)
    (define-key-after menu [mm-agent-explain]
      '(menu-item "Explain" mm-agent-explain))
    (define-key-after menu [mm-agent-pair]
      '(menu-item "Pair" mm-agent-pair))
    (define-key-after menu [mm-agent-review]
      '(menu-item "Review" mm-agent-review-region-or-buffer)))
  menu)

(add-hook 'context-menu-functions #'mm-agent-context-menu 95)

(with-eval-after-load 'mm-home
  (mm-home-add "Review" "Ask agent" #'mm-agent-chat)
  (mm-home-add "Review" "Agent review" #'mm-agent-review-region-or-buffer)
  (mm-home-add "Review" "Review diff" #'mm-agent-review-diff
               (lambda () (mm-program-p "git")))
  (mm-home-add "Review" "Agent shell" #'mm-agent-shell
               (lambda () (and (mm-program-p "node") (mm-program-p "claude-agent-acp")))))

(defun mm-agent--chat-buttons ()
  "Add Send and Menu buttons to gptel chat buffers."
  (unless (seq-some (lambda (button) (eq (cadr button) #'mm-agent-send))
                    mm-mode-line-buttons)
    (mm-mode-line-add-button "Send" #'gptel-send "Send to the agent")
    (mm-mode-line-add-button "Menu" #'mm-agent-menu "gptel menu")))

(add-hook 'gptel-mode-hook #'mm-agent--chat-buttons)

(provide 'mm-agent)
;;; mm-agent.el ends here
