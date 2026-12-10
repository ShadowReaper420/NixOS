# Secrets (sops-nix)

`secrets.yaml` is encrypted to two keys, and either one can decrypt it:

- **This PC's SSH host key** (`/etc/ssh/ssh_host_ed25519_key`): decrypts at
  boot, with no prompt. Only root can read it.
- **Your password key** (`flugel.age` here, copied to
  `~/.config/sops/age/keys.txt`): an age key encrypted with a password.
  `sops` asks for the password when you edit. It's safe to commit, and with
  a clone of this repo and the password you can always get your secrets
  back, even if this PC's host key is lost.

Nothing is decrypted until `secrets.yaml` exists, so the steps below can be
done whenever you're ready. Run them from the repo root, after a rebuild
that includes the sops aspect (it installs `sops`, `age` and `ssh-to-age`).

1. Create this PC's host key (there's no SSH server, so nothing made one):

       sudo ssh-keygen -t ed25519 -N "" -f /etc/ssh/ssh_host_ed25519_key

2. Create your password key. It asks for the password twice and prints
   `Public key: age1...`; keep that line:

       age-keygen | age -p -o secrets/flugel.age
       mkdir -p ~/.config/sops/age
       cp secrets/flugel.age ~/.config/sops/age/keys.txt

3. Get this PC's public key:

       sudo cat /etc/ssh/ssh_host_ed25519_key.pub | ssh-to-age

4. Put the two `age1...` keys into `.sops.yaml` in place of the placeholders.

5. Create the secrets file. It opens your editor; enter your SSH key and the
   Pi-hole password like this (keep the indentation):

       sops secrets/secrets.yaml

       ssh:
         id_ed25519: |
           -----BEGIN OPENSSH PRIVATE KEY-----
           ...
           -----END OPENSSH PRIVATE KEY-----
       pihole:
         web-password: your-password

6. Move your current key out of the way (the secret is linked in its place),
   track the new files, and rebuild:

       mv ~/.ssh/id_ed25519 ~/.ssh/id_ed25519.bak
       git add .sops.yaml secrets/
       os-rebuild --switch

   Once `ssh -T git@github.com` (or wherever you use the key) works, delete
   `~/.ssh/id_ed25519.bak` and `/etc/pihole/web-password.env`.

To change a secret later: `sops secrets/secrets.yaml`, then rebuild.
