;;; mm-agent.el --- Mobilemacs: ask and review with an LLM agent -*- lexical-binding: t; -*-

;;; Commentary:

;; Two ways to work with an agent from the phone:
;;
;; - gptel (pure Emacs Lisp, works without Termux): chat, and one-tap
;;   review of the selection, the buffer, or the uncommitted diff.  The
;;   answer streams into a review buffer in Markdown/Org.
;;
;; - agent-shell (optional): a full coding agent (Claude Code through
;;   ACP), for when Termux provides Node and the ACP adapter.  It is
;;   installed the first time you start it, not before.
;;
;; API keys are never stored here.  gptel reads them from auth-source:
;; put a line like this in ~/.authinfo (or ~/.authinfo.gpg):
;;
;;   machine api.anthropic.com login apikey password YOUR-KEY

;;; Code:

(require 'mm-core)
(require 'mm-platform)

(declare-function gptel "gptel")
(declare-function gptel-send "gptel")
(declare-function gptel-mode "gptel")
(declare-function gptel-menu "gptel-transient")
(declare-function gptel-make-anthropic "gptel-anthropic")
(declare-function gptel-api-key-from-auth-source "gptel")
(declare-function agent-shell-anthropic-start-claude-code "agent-shell-anthropic")
(declare-function mm-home-add "mm-home")
(declare-function mm-mode-line-add-button "mm-modeline")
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

(defun mm-agent--review (what text mode)
  "Ask the agent to review TEXT, described as WHAT, shown in MODE."
  (unless (mm-agent--gptel-p) (user-error "gptel is not available"))
  (let ((buffer (get-buffer-create (format "*Review: %s*" what))))
    (with-current-buffer buffer
      (erase-buffer)
      (org-mode)
      (require 'gptel)
      (gptel-mode 1)
      (insert "* " (format mm-agent-review-prompt what) "\n\n"
              "#+begin_src " (string-remove-suffix "-mode" (symbol-name mode)) "\n"
              text
              (if (string-suffix-p "\n" text) "" "\n")
              "#+end_src\n\n")
      (goto-char (point-max))
      (gptel-send))
    (pop-to-buffer buffer)))

(defun mm-agent-review-region-or-buffer ()
  "Ask the agent to review the selection, or the whole buffer."
  (interactive)
  (if (use-region-p)
      (mm-agent--review "selection"
                        (buffer-substring-no-properties (region-beginning) (region-end))
                        major-mode)
    (mm-agent--review (buffer-name)
                      (buffer-substring-no-properties (point-min) (point-max))
                      major-mode)))

(defun mm-agent-review-diff ()
  "Ask the agent to review the uncommitted changes of this repository."
  (interactive)
  (unless (mm-program-p "git") (user-error "git is not available"))
  (let ((diff (with-temp-buffer
                (call-process "git" nil t nil "diff" "HEAD")
                (buffer-string))))
    (when (string-empty-p diff) (user-error "No uncommitted changes"))
    (mm-agent--review "diff" diff 'diff-mode)))

(defun mm-agent-shell ()
  "Start a Claude Code session through agent-shell (needs Termux Node)."
  (interactive)
  (unless (mm-program-p "node")
    (user-error "agent-shell needs Node.js from Termux: pkg install nodejs"))
  (unless (mm-package agent-shell)
    (user-error "agent-shell could not be installed"))
  (agent-shell-anthropic-start-claude-code))

;;; Touch entry points

(defun mm-agent-context-menu (menu _click)
  "Add an agent review entry to the context MENU."
  (define-key-after menu [mm-agent-review]
    '(menu-item "Ask agent to review" mm-agent-review-region-or-buffer))
  menu)

(add-hook 'context-menu-functions #'mm-agent-context-menu 95)

(with-eval-after-load 'mm-home
  (mm-home-add "Review" "Ask agent" #'mm-agent-chat)
  (mm-home-add "Review" "Agent review" #'mm-agent-review-region-or-buffer)
  (mm-home-add "Review" "Review diff" #'mm-agent-review-diff
               (lambda () (mm-program-p "git")))
  (mm-home-add "Review" "Agent shell" #'mm-agent-shell
               (lambda () (mm-program-p "node"))))

(defun mm-agent--chat-buttons ()
  "Add Send and Menu buttons to gptel chat buffers."
  (mm-mode-line-add-button "Send" #'gptel-send "Send to the agent")
  (mm-mode-line-add-button "Menu" #'mm-agent-menu "gptel menu"))

(add-hook 'gptel-mode-hook #'mm-agent--chat-buttons)

(provide 'mm-agent)
;;; mm-agent.el ends here
