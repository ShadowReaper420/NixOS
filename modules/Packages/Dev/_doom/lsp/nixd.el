;;; lsp/nixd.el -*- lexical-binding: t; -*-

(defconst +nix-flake "/home/flugel/Work/Repos/NixOS")

(after! lsp-mode
  (add-to-list 'lsp-disabled-clients '(nix-mode . nix-nil))
  (setq lsp-nix-nixd-server-path "nixd"
        lsp-nix-nixd-formatting-command ["alejandra"]
        lsp-nix-nixd-nixpkgs-expr
        (format "import (builtins.getFlake \"%s\").inputs.nixpkgs { }" +nix-flake)
        lsp-nix-nixd-nixos-options-expr
        (format "(builtins.getFlake \"%s\").nixosConfigurations.home.options" +nix-flake)
        lsp-nix-nixd-home-manager-options-expr
        (format "(builtins.getFlake \"%s\").nixosConfigurations.home.options.home-manager.users.type.getSubOptions []" +nix-flake)))

(after! apheleia
  (setf (alist-get 'alejandra apheleia-formatters) '("alejandra" "--quiet" "-"))
  (setf (alist-get 'nix-mode apheleia-mode-alist) 'alejandra))
