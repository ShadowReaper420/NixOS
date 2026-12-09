;;; lsp/nixd.el -*- lexical-binding: t; -*-

(use-package nix-mode
  :after lsp-mode
  :ensure t
  :hook
  (nix-mode . lsp-deferred) ;; So that envrc mode will work
  :custom
  (lsp-disabled-clients '((nix-mode . nix-nil))) ;; Disable nil so that nixd will be used as lsp-server
  :config
  (setq lsp-nix-nixd-server-path "nixd"
        lsp-nix-nixd-formatting-command [ "alejandra" ]
        lsp-nix-nixd-nixpkgs-expr "import <nixpkgs> { }"
        lsp-nix-nixd-nixos-options-expr "(builtins.getFlake \"/home/flugel/NixOS-Dev/Nixos\").nixosConfigurations.home.options"
        lsp-nix-nixd-home-manager-options-expr "(builtins.getFlake \"/home/flugel/NixOS-Dev/Nixos\").nixosConfigurations.home.options.home-manager.users.type.getSubOptions []"))

(add-hook! 'nix-mode-hook
           ;; enable autocompletion with company
           (setq company-idle-delay 0.1))
