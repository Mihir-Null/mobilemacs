# Mobilemacs

A touch-first Emacs configuration for reading Helheim notes, capturing tasks and reviewing small changes on Android. **Home** opens with Find note, Search and quick capture. The bottom bar switches between Home, Library, Projects and Notes. Inside a document it offers Back, Edit or Done, Links when available, More and Home.

| Home | Library | Notes |
|---|---|---|
| ![Home in dark mode](docs/screenshots/dark.png) | ![Collections with saved HTML and Org notes](docs/screenshots/library.png) | ![Daily capture, open tasks and sync controls](docs/screenshots/notes.png) |
| **Projects** | **Git** | **Reader** |
| ![Choose a checkout](docs/screenshots/projects.png) | ![Review a checkout and stage one file](docs/screenshots/git.png) | ![Inline parity equations above a Python block](docs/screenshots/reader.png) |

[Light Home](docs/screenshots/home.png) and the screenshots above use graphical Emacs with sample files in a phone-sized desktop frame. Android system dialogs and the Gitling picker need an actual phone.

## Update an existing installation

Quit Emacs with `M-x save-buffers-kill-emacs`. If the checkout already tracks the branch you want, run `git -C ~/mobilemacs pull --ff-only` in paired Termux and reopen Emacs. No reinstall or new APK is needed. After merging a feature branch, switch to the default branch first.

```sh
git -C ~/mobilemacs fetch origin &&
git -C ~/mobilemacs switch main &&
git -C ~/mobilemacs pull --ff-only origin main
```

The default personal folder is now **Termux** `~/org`. A saved folder setting takes precedence. Existing folders stay in place. Set up a new clone before starting your first capture, or use **Notes → Set folder** to select your existing checkout.

## Install from paired Termux

Use matching signed builds of [Emacs and Termux](https://github.com/Mihir-Null/emacs-termux-builder) with the same shared user ID. Open each app once. Save your work and quit Emacs with `M-x save-buffers-kill-emacs`. In **Termux** run the following.

```sh
pkg install git python typst ripgrep
git clone https://github.com/Mihir-Null/mobilemacs.git ~/mobilemacs
bash ~/mobilemacs/scripts/install-termux.sh --with-quantum-notes
```

The optional flag clones the [public example collection](https://github.com/Mihir-Null/quantum-notes) if missing. The installer backs up an existing Emacs app config as `.emacs.d.before-mobilemacs-TIMESTAMP` and links the checkout to `/data/data/org.gnu.emacs/files/.emacs.d`. It leaves Termux's own `~/.emacs.d` alone. Keep the checkout in Termux private storage. A separate Emacs app `~/.emacs` or `~/.emacs.el` takes precedence, so the installer stops if one exists.

Restart Emacs and tap **Library**. To update later, run `git -C ~/mobilemacs pull --ff-only` from Termux and restart Emacs. To roll back, quit Emacs, verify the target with `readlink /data/data/org.gnu.emacs/files/.emacs.d`, unlink that symlink and rename the printed backup to `.emacs.d`. The checkout stays intact.

The configuration also works by placing this repository directly at the **Emacs app's** `~/.emacs.d`. It needs Emacs 30 or newer. Android starts with built-in completion and no package downloads. Git and ripgrep are optional for browsing. Python serves interactive HTML and runs Python blocks. Typst renders inline math.

## Notes and automatic sync

Open **Notes** for Today, Capture, Add task, Tasks, Agenda and Find note. If the checkout has a top-level `Home.org`, **Open index** goes straight there. Capture appends to `daily/YYYY-MM-DD.org`. Tap a task to visit its heading or mark it done. Other collections stay outside the task list and agenda.

1. Use a dedicated local clone. For a GitHub repository named Notes under your own account, run the commands below in paired Termux. If already signed in, skip login. If you already have a clone, skip cloning and select its root instead. Leave any existing `~/org` files intact.

   ```sh
   pkg install git gh python
   gh auth login --hostname github.com --git-protocol https --web
   gh auth setup-git
   gh repo clone "$(gh api user --jq .login)/Notes" "$HOME/org"
   git -C "$HOME/org" var GIT_AUTHOR_IDENT
   ```

2. If Git reports a missing identity, configure `git -C ~/org config user.name` and `git -C ~/org config user.email` with your preferred name and commit email. Check the remote and upstream with `git -C ~/org remote -v` and `git -C ~/org branch -vv`. Use only a trusted repository. Git hooks and filters run with the app's permissions.
3. Restart Emacs. Choose **Notes → Set folder** and accept `/data/data/com.termux/files/home/org/`, or tap **Enable sync** if that folder is already selected. Confirm automatic sync once. A folder that isn't a Git checkout still supports local notes.
4. Try **Add task**, wait for **Synced**, then check the daily file in your remote. **Git review** shows local changes. **Pause** stops future jobs and leaves a running job to finish. Use **Enable sync** to resume.

### What gets sent

- Only eligible `.org` files saved by Emacs in the enrolled primary folder enter the queue, including saves on focus loss. A save covers the entire file. Attachments, exported files, deletions, unrelated staged files and other projects require manual Git actions. Enrollment and pending file hashes live under the ignored `var/` directory.
- While Emacs is running, startup, focus and saves trigger an asynchronous check. Changes saved offline stay local and retry after a network failure. This is not an Android background service.
- Sync checks the upstream, fast-forwards compatible changes, commits only queued files, then pushes to that branch. It never forces a push. A simultaneous edit to the same page, divergent history, staged work, unknown local commits or a changed branch or remote stops automatic writes.
- If paused, review `git -C ~/org status` and `git -C ~/org diff` in Termux. Reconcile the changes, then tap **Sync now**. A changed branch or remote must match the original destination again. For a deleted or renamed pending file, `M-x mm-sync-forget-pending` asks before clearing the queue. It leaves local files and commits alone. Save wanted edits again and tap **Sync now**.

## Projects and Gitling

**Projects** lists pinned folders, Emacs projects and checkouts under Termux home and `~/Projects`. **Add folder** pins another folder. Select a project to browse Files, open its Library, Find note or Search. Switching projects keeps your personal index, agenda and sync target intact.

- **Local checkout** → **Git** shows the branch and changed files. Review Diff or Log, Stage an entire selected file and Commit the staged set. Pull requires a clean worktree and fast-forwards only. Push uses the current branch's upstream. These operations ask first. The built-in Git panel uses Termux's Git identity and authentication. A sync-managed checkout offers review and Sync now until you pause it.
- **Gitling** → use the Android picker to grant a folder, then return and **Refresh**. If the Gitling provider is unavailable, check that its document provider is enabled. Emacs can read, search and, with write permission, edit the documents. Use Gitling itself for Git operations. Its [document provider](https://github.com/maneeshacooray/Gitling/blob/master/app/src/main/java/com/manichord/mgit/documents/GitlingDocumentsProvider.kt) hides Git internals. Use a local clone for subprocesses such as Run, Typst and the HTML server. Keep a single sync owner per checkout.

## Fonts and navigation

The new panels use native Emacs faces and text buttons. They work without SVG support, a Nerd Font or an extra UI package. **Home → More → Extra keys** toggles the old controls for the session. The old layout used two separate, left-aligned native bars, one for modifiers and arrows and one for commands.

### Install the recommended fonts

Save your work and quit Emacs with `M-x save-buffers-kill-emacs`. From **paired Termux** run these commands after updating the checkout.

```sh
pkg install -y curl ttf-dejavu &&
bash ~/mobilemacs/scripts/install-fonts-termux.sh
```

Reopen Emacs and tap **Home → More → Fonts** to check the active families. You can also run `M-x mm-fonts-status`.

| Where | Preferred family |
|---|---|
| Code, Org source blocks and tables | JetBrainsMono Nerd Font Mono |
| Note prose | DejaVu Serif |
| Buttons, headings on panels and navigation | Roboto from Android |
| Unicode math operators and arrows in plain prose | DejaVu Sans |

The [installer](scripts/install-fonts-termux.sh) verifies the SHA-256 hashes of the four fixed-width styles from [Nerd Fonts v3.5.1](https://github.com/ryanoasis/nerd-fonts/tree/v3.5.1/patched-fonts/JetBrainsMono/Ligatures) and copies the regular, bold, italic or oblique, and bold italic or oblique styles of both DejaVu families from Termux. It writes only to the [Emacs user font folder](https://github.com/emacs-mirror/emacs/blob/emacs-31.1/doc/emacs/android.texi#L1061-L1077) at `/data/data/org.gnu.emacs/files/fonts/`. Android system fonts and the Termux terminal theme stay unchanged.

If you skip installation, Mobilemacs uses available alternatives. On Android it keeps the built-in Noto Serif mapping until it detects DejaVu Serif. To change the choices, copy `mm-font-families` from [mm-fonts.el](lisp/mm-fonts.el) into `private.el` as a `setq` and edit the preference order. Exported HTML, PDFs and rendered Typst images retain their own typography.

## Reading notes and exports

Library includes the personal folder and Termux `~/quantum-notes` by default. Use Projects for another checkout, or add it to `mm-notes-extra-directories` to include it in global searches. Only the personal folder can be enrolled for automatic sync.

- **Library** groups Org files by collection. **Find note** searches titles and headings with IDs. **Search** looks inside notes. Files without IDs stay unchanged. Scratch notes are included, while dependencies, hidden folders and generated output trees are skipped.
- Select a note to open its same-name HTML, then PDF if HTML is unavailable. The reader looks next to the source and in the collection's `_site/` tree. Tap **Open export** for a differently named or standalone document. An explicit figure link opens that figure separately.
- Use Android Back to return to the inline reader. Tap **HTML** or **PDF** in the header to reopen a saved export. Heading jumps stay in Org. Saving source edits does not update an old export. Render it in desktop Helheim and sync the output and assets together.
- **Without an export**, standalone Typst blocks become inline PNGs. Missing tools, unsupported imports and compiler errors show a short message. Tap **Edit** to reveal the original source. **Done** saves and restores the reader. Modified files also save when Emacs loses focus.
- Tap headings to fold, pinch to zoom and swipe horizontally to switch buffers. **Links** shows Org ID backlinks. **Home → More → Terminal** starts Zsh with Termux's home when installed, otherwise Bash. Emacs retains its own home and uses Bash for shell commands.

### Interactive Quarto pages

Try `template.org` for a full HTML example, or the figure link in `scratch/scratch.org`. Keep `template_files/`, generated `assets/typst-render/template/` and referenced images beside the export. Quarto OJS needs HTTP. The preview helper serves one page and its display assets on a random loopback port under a random URL. It closes after 15 minutes, when you open another export, on Emacs exit or via `M-x mm-preview-stop`. PDFs open via a temporary copy in the Android viewer.

Only open trusted pages. Their JavaScript can make network requests. The half-life example loads Pyodide from a CDN, so it needs internet access. For pages with custom resources outside the supported asset locations, use a self-contained export where possible.

## Run and collaborate

1. Tap inside a Python or shell block, or open a Python or shell script. Tap **Run** and confirm. Output opens separately with a **Stop** button. Each run uses a fresh interpreter in the source directory with your app permissions. Only run trusted code. The runner reads code from standard input and skips Babel headers, persistent kernels and Quarto execution.
2. Select text or tap a block or section, then **Explain** or **Pair**. Without a selection, non-Org files provide the whole buffer. **Review diff** uses tracked changes against Git HEAD. Check the editable draft for sensitive material.
3. Choose **Copy**, **Share** through Android, or **Send** through gptel. Drafting is local. Share can hand off to a compatible chat app. Sending via gptel needs separate API access. No suggested edits are applied automatically.

### Personal settings

Use `private.el` in the checkout, ignored by Git. Paths beginning with `~/` in Emacs Lisp refer to the Emacs app home. These settings add a second Termux checkout.

```elisp
(when (eq system-type 'android)
  (setq mm-notes-extra-directories
        '("/data/data/com.termux/files/home/quantum-notes/"
          "/data/data/com.termux/files/home/Projects/course-notes/")))
(setq mm-theme 'modus-vivendi
      mm-font-height 150)
;; (setq mm-typst-enabled nil) ; disable compilation for untrusted notes
;; (setq mm-install-completion-packages t) ; Vertico, Orderless, Marginalia
;; (setq mm-modules (remove 'mm-agent mm-modules))
```

The optional **Send** action uses gptel's Anthropic backend. Configure `auth-source` in the Emacs home with host `api.anthropic.com` and login `apikey`, and choose a supported `mm-agent-model`. Keep credentials outside the checkout. For a fully offline configuration set `(setq mm-install-packages nil)`. Magit is optional. Agent shell requires Node, the separate `claude-agent-acp` adapter and its own authentication.

## Verification

```sh
make test-offline  # ERT, local Git sync, preview and installer tests
make compile       # warnings treated as errors
make clean         # remove compiled Lisp after testing
make test-gui      # simulated touch gestures in Xvfb
make screenshots   # original phone-sized scenes, needs ImageMagick
```

On Android, check `M-: mm-load-errors` for startup problems and `M-: (executable-find "typst")` for pairing. Test **Library → A half-life experiment** in the browser and **Library → Bacon–Shor reference** for inline math. Try an edit on a scratch note before changing permanent notes.
