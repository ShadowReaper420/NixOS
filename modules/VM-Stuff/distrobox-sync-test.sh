#!/usr/bin/env bash
# Tests distrobox-sync.sh against fake podman/distrobox/pacman/yay/distrobox-export.
# Usage: bash distrobox-sync-test.sh distrobox-sync.sh   (needs jq)
set -u
SCRIPT=$1
T=$(mktemp -d); export FAKE=$T/fake; mkdir -p "$FAKE/boxes" "$T/bin" "$T/inbox"
export HOME=$T/home XDG_STATE_HOME=$T/state; mkdir -p "$HOME"
pass=0; fail=0
check() { if eval "$2"; then echo "  ok   $1"; pass=$((pass+1)); else echo "  FAIL $1"; fail=$((fail+1)); fi; }

# --- host side -------------------------------------------------------------
cat > "$T/bin/podman" <<'S'
#!/usr/bin/env bash
[ "$1 $2" = "container exists" ] && [ -d "$FAKE/boxes/$3" ]
S
cat > "$T/bin/notify-send" <<'S'
#!/usr/bin/env bash
echo "$*" >> "$FAKE/notifications"
S
cat > "$T/bin/distrobox" <<'S'
#!/usr/bin/env bash
cmd=$1; shift
case "$cmd" in
  create)
    while [ $# -gt 0 ]; do case "$1" in --name) n=$2; shift;; --image) i=$2; shift;; --init-hooks) h=$2; shift;; esac; shift; done
    [ -n "${FAIL_CREATE:-}" ] && exit 1
    mkdir -p "$FAKE/boxes/$n/bin"; echo "$i" > "$FAKE/boxes/$n/image"; echo "${h:-}" > "$FAKE/boxes/$n/hooks"
    touch "$FAKE/boxes/$n/packages" "$FAKE/boxes/$n/exports"; echo "$n" >> "$FAKE/creates" ;;
  rm)
    n=${@: -1}; rm -rf "$FAKE/boxes/$n"; echo "$n" >> "$FAKE/removes" ;;
  enter)
    while [ "$1" != "--" ]; do [ "$1" = --name ] && { n=$2; shift; }; shift; done; shift
    [ -d "$FAKE/boxes/$n" ] || exit 1
    echo "$n" >> "$FAKE/enters"
    BOX=$FAKE/boxes/$n PATH="$INBOX:$FAKE/boxes/$n/bin:$PATH" "$@" ;;
esac
S
# --- inside a container ----------------------------------------------------
export INBOX=$T/inbox
cat > "$T/inbox/sudo" <<'S'
#!/usr/bin/env bash
[ "$1" = DEBIAN_FRONTEND=noninteractive ] && shift
exec "$@"
S
cat > "$T/inbox/pacman" <<'S'
#!/usr/bin/env bash
op=$1; shift
pkgs=(); for a in "$@"; do case "$a" in -*) ;; *) pkgs+=("$a");; esac; done
for p in "${pkgs[@]}"; do
  if [ -f "$FAKE/fail_$p" ]; then
    # fail_<pkg> containing "once": only fails in a container that existed before this run
    if [ "$(cat "$FAKE/fail_$p")" != once ] || [ -f "$BOX/fresh" ]; then echo "error: target not found: $p" >&2; exit 1; fi
  fi
done
case "$op" in
  -Syu|-S) for p in "${pkgs[@]}"; do grep -qx "$p" "$BOX/packages" || echo "$p" >> "$BOX/packages"; printf '#!/bin/sh\n' > "$BOX/bin/$p"; chmod +x "$BOX/bin/$p"; done ;;
  -Rns) for p in "${pkgs[@]}"; do grep -qx "$p" "$BOX/packages" || { echo "error: target not found: $p" >&2; exit 1; }; sed -i "/^$p\$/d" "$BOX/packages"; rm -f "$BOX/bin/$p"; done ;;
esac
S
cat > "$T/inbox/yay" <<'S'
#!/usr/bin/env bash
for a in "$@"; do case "$a" in -*) ;; *) echo "$a" >> "$BOX/packages"; echo "aur:$a" >> "$BOX/aur";; esac; done
S
cat > "$T/inbox/distrobox-export" <<'S'
#!/usr/bin/env bash
kind=""; item=""; del=0
while [ $# -gt 0 ]; do case "$1" in --app) kind=app; item=$2; shift;; --bin) kind=bin; item=$(basename "$2"); shift;; --delete) del=1;; esac; shift; done
[ -n "$item" ] || exit 1
if [ $del = 1 ]; then sed -i "/^$kind:$item\$/d" "$BOX/exports"; else grep -qx "$kind:$item" "$BOX/exports" || echo "$kind:$item" >> "$BOX/exports"; fi
S
chmod +x "$T"/bin/* "$T"/inbox/*
export PATH=$T/bin:$PATH

cfg() {  # cfg NAME IMAGE PACKAGES-JSON AUR-JSON APPS-JSON BINS-JSON [more containers json]
  jq -n --arg img "$2" --argjson p "$3" --argjson a "$4" --argjson ap "$5" --argjson b "$6" --argjson extra "${7:-{\}}" \
    "{containers: ({\"$1\": {image: \$img, distro: \"arch\", packages: \$p, aur: \$a, apps: \$ap, bins: \$b, init: [\"echo hi\"]}} + \$extra)}" > "$T/config.json"
}
run() { : > "$FAKE/enters"; bash "$SCRIPT" "$T/config.json" > "$T/out" 2>&1; echo $? > "$T/rc"; }
count() { [ -f "$FAKE/$1" ] && grep -c . "$FAKE/$1" || true; }
B=$FAKE/boxes/dev

echo "first run creates the container and installs everything"
cfg dev quay.io/toolbx/arch-toolbox:latest '["git","htop"]' '["yay-pkg"]' '["htop"]' '["git"]'
run
check "exit 0" '[ "$(cat $T/rc)" = 0 ]'
check "created once" '[ "$(count creates)" = 1 ]'
check "repo and AUR packages installed" 'grep -qx git $B/packages && grep -qx htop $B/packages && grep -qx aur:yay-pkg $B/aur'
check "app and command exported" 'grep -qx app:htop $B/exports && grep -qx bin:git $B/exports'
check "init hooks passed to create" 'grep -q "echo hi" $B/hooks'
touch "$B/fresh"   # from now on this is a container that existed before the run

echo "unchanged config does nothing"
run
check "says up to date and never enters the container" 'grep -q "up to date" $T/out && [ "$(count enters)" = 0 ]'

echo "changed packages and exports update in place"
cfg dev quay.io/toolbx/arch-toolbox:latest '["htop","ripgrep"]' '["yay-pkg"]' '[]' '["nosuchcmd","rg"]'
printf '#!/bin/sh\n' > "$B/bin/rg"; chmod +x "$B/bin/rg"
run
check "exit 0" '[ "$(cat $T/rc)" = 0 ]'
check "not recreated" '[ "$(count creates)" = 1 ]'
check "ripgrep added, git removed" 'grep -qx ripgrep $B/packages && ! grep -qx git $B/packages'
check "dropped app unexported, new command exported" '! grep -qx app:htop $B/exports && grep -qx bin:rg $B/exports'
check "an export whose command doesn't exist only warns" 'grep -q "warning: couldn.t export command nosuchcmd" $T/out'

echo "a failing in-place update falls back to rebuilding"
echo once > "$FAKE/fail_ripgrep"
cfg dev quay.io/toolbx/arch-toolbox:latest '["htop","ripgrep","fd"]' '["yay-pkg"]' '[]' '["rg"]'
run
check "exit 0" '[ "$(cat $T/rc)" = 0 ]'
check "recreated" '[ "$(count creates)" = 2 ] && grep -q "rebuilding from scratch" $T/out'
check "the rebuilt container has everything" 'grep -qx fd $B/packages && grep -qx ripgrep $B/packages && grep -qx aur:yay-pkg $B/aur'
check "a notification says so" 'grep -q "Rebuilding dev" $FAKE/notifications'
rm -f "$FAKE/fail_ripgrep"; touch "$B/fresh"

echo "if the rebuild fails too, it reports and retries next time"
echo always > "$FAKE/fail_nope"
cfg dev quay.io/toolbx/arch-toolbox:latest '["htop","nope"]' '[]' '[]' '[]'
run
check "exit 1 with a failure notification" '[ "$(cat $T/rc)" = 1 ] && grep -q "Distrobox sync failed" $FAKE/notifications'
rm -f "$FAKE/fail_nope"
cfg dev quay.io/toolbx/arch-toolbox:latest '["htop"]' '[]' '[]' '[]'
run
check "next run (fixed config) brings it back, not 'leaving it alone'" '[ "$(cat $T/rc)" = 0 ] && ! grep -q "leaving it alone" $T/out && grep -qx htop $B/packages'
touch "$B/fresh"

echo "a new image rebuilds"
n=$(count creates)
cfg dev docker.io/library/archlinux:latest '["htop"]' '[]' '[]' '[]'
run
check "recreated from the new image" '[ "$(count creates)" = $((n+1)) ] && grep -qx docker.io/library/archlinux:latest $B/image'

echo "containers it didn't make are left alone"
mkdir -p "$FAKE/boxes/mine"
cfg dev docker.io/library/archlinux:latest '["htop"]' '[]' '[]' '[]' '{"mine": {"image": "x", "distro": "arch", "packages": [], "aur": [], "apps": [], "bins": [], "init": []}}'
run
check "reports it and doesn't touch it" 'grep -q "mine.*leaving it alone" $T/out && [ -d $FAKE/boxes/mine ] && ! grep -qx mine $FAKE/removes 2>/dev/null'

echo "a container dropped from the config is removed"
cfg other docker.io/library/archlinux:latest '[]' '[]' '[]' '[]'
run
check "dev removed, its state gone, the unmanaged one kept" '[ ! -d $FAKE/boxes/dev ] && [ ! -d $XDG_STATE_HOME/distrobox-nix/dev ] && [ -d $FAKE/boxes/mine ]'

echo; echo "$pass passed, $fail failed"; [ $fail = 0 ]
