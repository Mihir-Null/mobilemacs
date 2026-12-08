# Mobilemacs

An Emacs configuration for native Android Emacs (30+) with Termux, built for touch.
It is for reading notes and repositories, small edits, and reviewing what an agent changed.

| Home | Reading a note | Drawer | Backlinks |
|---|---|---|---|
| ![Home](docs/screenshots/01-home.png) | ![Note](docs/screenshots/02-note.png) | ![Drawer](docs/screenshots/03-sidebar.png) | ![Backlinks](docs/screenshots/04-backlinks.png) |

## Install on Android

1. Install Emacs and Termux from the same source (F-Droid, or the
   [sfdroid builds](https://sourceforge.net/projects/android-ports-for-gnu-emacs/files/termux/)),
   so that they share a user ID and Emacs can run Termux programs (verify for your source).
2. In Termux: `pkg install git ripgrep`.
3. Clone this repository as your Emacs directory:
   `git clone https://github.com/Mihir-Null/mobilemacs ~/.emacs.d`
   (run in Termux, then point Emacs at it, or clone from inside Emacs with Eshell).
4. Start Emacs. On first start it installs vertico, orderless, marginalia,
   magit and gptel from GNU/NonGNU ELPA and MELPA. Grant storage access when asked.

Set `MOBILEMACS_NO_INSTALL=1` to skip package installation. Every module
works without its packages and falls back to built-in Emacs features.

## Personal settings: `private.el`

`private.el` next to `init.el` is loaded before the modules and is
ignored by Git. For example:

```elisp
(setq mm-notes-directory "~/storage/shared/notes/")  ; your org-node/Org directory
(setq mm-theme 'modus-vivendi)                        ; dark theme
(setq mm-font-height 150)
(setq mm-read-first 'notes)    ; open only notes read-only (t = all files, nil = off)
(setq mm-modules (remove 'mm-agent mm-modules))      ; turn a module off
```

All options are in `M-x customize-group RET mobilemacs`.

### Agent key

The agent module uses gptel with the Anthropic API. Put the key in
`~/.authinfo` (or `~/.authinfo.gpg`), never in this repository:

```
machine api.anthropic.com login apikey password <your key>
```

## How to use it

- **Bottom bars.** The key row has Ctrl, Meta, Esc, Tab, arrows and Kbd
  (show the keyboard). The tool bar has Back, Home, Files, Open, Undo, Save, M-x.
- **Mode line.** Tap ● to save, the buffer name to switch buffer, the mode
  name for its menu, ⋮ for the context menu, ✕ to close. Notes show Links (backlinks).
- **Reading first.** Existing files open read-only, so taps do not raise
  the keyboard. Tap Edit to type; tap Done to save and hide the keyboard.
  In read mode a tap on an Org heading folds it.
- **Gestures.** Tap moves point and follows links. Long-press selects a
  word and opens a menu with Copy, Cut, Show keyboard and text size.
  Swipe sideways for previous/next buffer. Pinch changes text size.
- **Home** (`*Mobilemacs*`): buttons for files, notes, Git review, agent,
  view settings, and lists of recent files and projects.
- **Drawer** (Files button): Dired or the buffer list in a side window.
  On a phone it closes after you pick something.

### Notes (compatible with the desktop Helheim/org-node setup)

New notes are `TIMESTAMP--slug.org` with an ID drawer and `#+title`;
IDs use `%Y%m%dT%H%M%S`; daily notes are `daily/YYYY-MM-DD.org`;
attachments go in `org-attach/YEAR/ID`. Mobilemacs keeps its own small
index (`var/mm-notes-index.eld`) instead of org-mem, because org-mem's
el-job starts child Emacs processes (verify that this works on Android
before switching).

### Review

Magit when Git is installed (Termux `pkg install git`), else built-in VC.
The agent can review the region, the buffer or the current diff
(`mm-agent-review-diff`). `mm-agent-shell` starts Claude Code through
agent-shell and needs Node in Termux.

## Layout

```
early-init.el   frame layout, Termux PATH
init.el         package archives, module loader (errors reported, never fatal)
lisp/mm-*.el    one module per concern: core, platform, touch, keyboard,
                icons, toolbar, modeline, home, sidebar, read, notes,
                completion, review, agent
tests/          ERT tests, GUI gesture tests, screenshot harness
```

## Tests

```
make test          # ERT in batch, installs packages
make test-offline  # without packages (fallback paths)
make compile       # byte-compile, warnings are errors
make test-gui      # touch gestures fed to touch-screen.el (needs xvfb-run)
make screenshots   # phone-sized screenshots in screenshots/tmp (Xvfb, ImageMagick)
```

`test-gui` and `screenshots` need a GUI build (GTK or Lucid). The
gesture tests simulate touch events; real-device behaviour still needs
checking on a phone.
