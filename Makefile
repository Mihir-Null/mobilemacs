# Mobilemacs development targets.  EMACS can point at any Emacs 30+.
EMACS ?= emacs
BATCH  = $(EMACS) --batch -Q

.PHONY: test test-offline compile clean

test:            ## Load the config in batch and run every ERT test
	$(BATCH) -l tests/run.el

test-offline:    ## Same, without installing packages
	MOBILEMACS_NO_INSTALL=1 $(BATCH) -l tests/run.el

compile:         ## Byte-compile lisp/ and report warnings
	$(BATCH) -L lisp --eval '(setq user-emacs-directory (expand-file-name ".test-home/") byte-compile-error-on-warn t)' \
	  -f batch-byte-compile lisp/*.el

clean:
	rm -f lisp/*.elc
