# Mobilemacs development targets.  EMACS can point at any Emacs 30+.
EMACS ?= emacs
BATCH  = $(EMACS) --batch -Q

.PHONY: test test-offline test-gui screenshots compile clean

test:            ## Load the config in batch and run every ERT test
	$(BATCH) -l tests/run.el

test-offline:    ## Same, without installing packages
	python3 tests/test_preview.py
	python3 tests/test_notes_sync.py
	bash tests/install.sh
	MOBILEMACS_NO_INSTALL=1 $(BATCH) -l tests/run.el

test-gui:        ## Feed touch gestures to a real frame (needs xvfb-run)
	MM_GUI_LOG=/tmp/mm-gui.log xvfb-run -a $(EMACS) -Q -l tests/gui-run.el; \
	  status=$$?; cat /tmp/mm-gui.log; exit $$status

screenshots:     ## Phone-sized screenshots in screenshots/tmp (needs Xvfb, ImageMagick)
	tests/screenshot.sh $(EMACS)

compile:         ## Byte-compile lisp/ and report warnings
	$(BATCH) -L lisp --eval '(setq user-emacs-directory (expand-file-name ".test-home/") byte-compile-error-on-warn t)' \
	  -f batch-byte-compile lisp/*.el

clean:
	rm -f lisp/*.elc
