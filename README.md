# Mobilemacs

A touch-first Emacs configuration for reading Helheim notes on Android. Tap **Library** to browse your collections without bringing up the keyboard. Open a saved interactive page or paper, then return to Emacs for the underlying Org note.

| Library | Reading inline |
|---|---|
| ![Two note folders with Org and HTML entries](docs/screenshots/library.png) | ![Rendered parity equations above a runnable Python cell](docs/screenshots/reader.png) |

Phone-sized desktop Emacs simulation with example notes. The Android toolbar depends on the device's image support.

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

## Notes and exports

Place your own synced or cloned notes in **Termux** `~/Notes`. The default second folder is `~/quantum-notes`. Only the primary collection receives new notes, captures and daily entries. The library does not clone private notes, sync, commit, push or rebuild exports automatically.

- **Library** groups Org files by collection. **Find note** searches titles and headings with IDs. **Search** looks inside notes. Files without IDs stay unchanged. Scratch notes are included, while dependencies, hidden folders and generated output trees are skipped.
- Select a note to open its same-name HTML, then PDF if HTML is unavailable. The reader looks next to the source and in the collection's `_site/` tree. Tap **Open export** for a differently named or standalone document. An explicit figure link opens that figure separately.
- Use Android Back to return to the inline reader. Tap **HTML** or **PDF** in the header to reopen a saved export. Heading jumps stay in Org. Saving source edits does not update an old export. Render it in desktop Helheim and sync the output and assets together.
- **Without an export**, standalone Typst blocks become inline PNGs. Missing tools, unsupported imports and compiler errors show a short message. Tap **Edit** to reveal the original source. **Done** saves and restores the reader. Modified files also save when Emacs loses focus.
- Tap headings to fold, pinch to zoom and swipe horizontally to switch buffers. **Links** shows Org ID backlinks. **Home → Terminal** starts Zsh with Termux's home when installed, otherwise Bash. Emacs retains its own home and uses Bash for shell commands.

### Interactive Quarto pages

Try `template.org` for a full HTML example, or the figure link in `scratch/scratch.org`. Keep `template_files/`, generated `assets/typst-render/template/` and referenced images beside the export. Quarto OJS needs HTTP. The preview helper serves one page and its display assets on a random loopback port under a random URL. It closes after 15 minutes, when you open another export, on Emacs exit or via `M-x mm-preview-stop`. PDFs open via a temporary copy in the Android viewer.

Only open trusted pages. Their JavaScript can make network requests. The half-life example loads Pyodide from a CDN, so it needs internet access. For pages with custom resources outside the supported asset locations, use a self-contained export where possible.

## Run and collaborate

1. Tap inside a Python or shell block, or open a Python or shell script. Tap **Run** and confirm. Output opens separately with a **Stop** button. Each run uses a fresh interpreter in the source directory with your app permissions. Only run trusted code. The runner reads code from standard input and skips Babel headers, persistent kernels and Quarto execution.
2. Select text or tap a block or section, then **Explain** or **Pair**. Without a selection, non-Org files provide the whole buffer. **Review diff** uses tracked changes against Git HEAD. Check the editable draft for sensitive material.
3. Choose **Copy**, **Share** through Android, or **Send** through gptel. Drafting is local. Share can hand off to a compatible chat app. Sending via gptel needs separate API access. No suggested edits are applied automatically.

### Personal settings

Use `private.el` in the checkout, ignored by Git. Paths beginning with `~/` in Emacs Lisp refer to the Emacs app home. For example, to add another Termux checkout:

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

The optional **Send** action uses gptel's Anthropic backend. Configure `auth-source` in the Emacs home with host `api.anthropic.com` and login `apikey`, and choose a supported `mm-agent-model`. Keep credentials outside the checkout. For a fully offline configuration set `(setq mm-install-packages nil)`. Magit loads on request with VC fallback. Agent shell requires Node, the separate `claude-agent-acp` adapter and its own authentication.

## Verification

```sh
make test-offline  # ERT, loopback preview and disposable installer tests
make compile       # warnings treated as errors
make clean         # remove compiled Lisp after testing
make test-gui      # simulated touch gestures in Xvfb
make screenshots   # original phone-sized scenes, needs ImageMagick
```

On Android, check `M-: mm-load-errors` for startup problems and `M-: (executable-find "typst")` for pairing. Test **Library → A half-life experiment** in the browser and **Library → Bacon–Shor reference** for inline math. Try an edit on a scratch note before changing permanent notes.
