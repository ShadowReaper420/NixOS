;;; Utils/ripgrep-posframe.el -*- lexical-binding: t; -*-

(defvar +rg-posframe-commands
  '(consult-ripgrep
    +default/search-project
    +default/search-other-project
    +default/search-project-for-symbol-at-point
    +default/search-cwd
    +default/search-other-cwd
    +vertico/project-search
    +vertico/project-search-from-cwd)
  "Commands whose vertico prompt opens in a floating frame.")

(use-package! vertico-posframe
  :after vertico
  :config
  (require 'vertico-multiform)
  (setq vertico-posframe-poshandler #'posframe-poshandler-frame-center
        vertico-posframe-border-width 2)
  (dolist (cmd +rg-posframe-commands)
    (add-to-list 'vertico-multiform-commands
                 `(,cmd posframe (vertico-count . 20))))
  (vertico-multiform-mode +1))
