#!/usr/bin/env bash
# Brings the distrobox containers declared in Nix (Distrobox.nix) in line with
# their config. Usage: distrobox-sync CONFIG.json
#
# For each container:
#   - missing, or its image changed  -> create it and install everything
#   - config changed                  -> update in place: install what's listed,
#                                        remove what was dropped, sync exports
#   - the in-place update fails       -> rebuild it from scratch (your home
#                                        folder is shared, so it's kept)
# Containers this script created that are no longer declared are removed.
# State (what was last applied) lives in $XDG_STATE_HOME/distrobox-nix/<name>.

set -uo pipefail

CONFIG=${1:?usage: distrobox-sync CONFIG.json}
STATE=${XDG_STATE_HOME:-$HOME/.local/state}/distrobox-nix
mkdir -p "$STATE"

failed=()

log()    { printf '[%s] %s\n' "$name" "$*"; }
notify() { command -v notify-send >/dev/null && notify-send -a Distrobox "$1" "$2" || true; }

exists()  { podman container exists "$1" 2>/dev/null; }
in_box()  { distrobox enter --no-tty --name "$name" -- bash -lc "$1"; }

# What the config wants for the current container
want()      { jq -r --arg n "$name" ".containers[\$n].$1" "$CONFIG"; }
want_list() { jq -r --arg n "$name" ".containers[\$n].$1[]" "$CONFIG"; }

# Package manager commands per distro
pm_install() {
  case "$distro" in
    arch)   echo "sudo pacman -Syu --noconfirm --needed" ;;
    debian) echo "sudo apt-get update && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y" ;;
    fedora) echo "sudo dnf install -y" ;;
  esac
}
pm_remove() {
  case "$distro" in
    arch)   echo "sudo pacman -Rns --noconfirm" ;;
    debian) echo "sudo DEBIAN_FRONTEND=noninteractive apt-get remove -y" ;;
    fedora) echo "sudo dnf remove -y" ;;
  esac
}

# Quote a list of words for the shell inside the container
quoted() { local out="" w; for w in "$@"; do out+=" $(printf '%q' "$w")"; done; printf '%s' "$out"; }

install_packages() {
  local pkgs=() aur=()
  mapfile -t pkgs < <(want_list packages)
  mapfile -t aur  < <(want_list aur)
  if [ ${#pkgs[@]} -gt 0 ]; then
    log "installing: ${pkgs[*]}"
    in_box "$(pm_install)$(quoted "${pkgs[@]}")" || return 1
  fi
  if [ ${#aur[@]} -gt 0 ]; then
    [ "$distro" = arch ] || { log "AUR packages only work on Arch"; return 1; }
    log "installing from the AUR: ${aur[*]}"
    # shellcheck disable=SC2016  # expands inside the container
    in_box 'command -v yay >/dev/null || {
      sudo pacman -S --noconfirm --needed git base-devel &&
      tmp=$(mktemp -d) && git clone --depth 1 https://aur.archlinux.org/yay-bin.git "$tmp" &&
      (cd "$tmp" && makepkg -si --noconfirm) ; rc=$?; rm -rf "$tmp"; exit $rc; }' || return 1
    in_box "yay -S --noconfirm --needed$(quoted "${aur[@]}")" || return 1
  fi
}

# Packages that were applied last time but aren't listed any more. Failing to
# remove one (say, something else still needs it) is only a warning.
remove_dropped() {
  local dir=$STATE/$name dropped=() all
  [ -f "$dir/packages" ] || return 0
  all=$( { want_list packages; want_list aur; } | sort -u)
  mapfile -t dropped < <(comm -23 <(sort -u "$dir/packages") <(printf '%s\n' "$all" | sed '/^$/d'))
  [ ${#dropped[@]} -gt 0 ] || return 0
  log "removing: ${dropped[*]}"
  in_box "$(pm_remove)$(quoted "${dropped[@]}")" || log "warning: couldn't remove some of: ${dropped[*]}"
}

# Make the exported apps and commands match the config
sync_exports() {
  local dir=$STATE/$name kind item
  for kind in apps bins; do
    local want_items=() had=()
    mapfile -t want_items < <(want_list "$kind")
    [ -f "$dir/$kind" ] && mapfile -t had < "$dir/$kind"
    for item in "${had[@]}"; do
      printf '%s\n' "${want_items[@]}" | grep -qxF -- "$item" && continue
      log "unexporting $item"
      if [ "$kind" = apps ]; then
        in_box "distrobox-export --app $(printf '%q' "$item") --delete" || true
      else
        in_box "distrobox-export --bin \"\$(command -v $(printf '%q' "$item"))\" --delete" || true
      fi
    done
    for item in "${want_items[@]}"; do
      log "exporting $item"
      if [ "$kind" = apps ]; then
        in_box "distrobox-export --app $(printf '%q' "$item")" || log "warning: couldn't export app $item"
      else
        in_box "p=\$(command -v $(printf '%q' "$item")) && distrobox-export --bin \"\$p\"" \
          || log "warning: couldn't export command $item"
      fi
    done
  done
}

record() {
  local dir=$STATE/$name
  mkdir -p "$dir"
  printf '%s\n' "$image" > "$dir/image"
  { want_list packages; want_list aur; } | sed '/^$/d' | sort -u > "$dir/packages"
  want_list apps > "$dir/apps"
  want_list bins > "$dir/bins"
  printf '%s\n' "$hash" > "$dir/hash"
}

create() {
  local hooks=() args=(--yes --name "$name" --image "$image")
  mapfile -t hooks < <(want_list init)
  [ ${#hooks[@]} -gt 0 ] && args+=(--init-hooks "$(IFS=';'; echo "${hooks[*]}")")
  log "creating from $image"
  distrobox create "${args[@]}" || return 1
  in_box true   # first entry runs the container's setup
}

rebuild() {
  if exists "$name"; then distrobox rm --force "$name" || return 1; fi
  rm -rf "${STATE:?}/$name"
  mkdir -p "$STATE/$name" && touch "$STATE/$name/managed"   # ours, even if this fails halfway
  create && install_packages && sync_exports
}

sync_one() {
  image=$(want image); distro=$(want distro)
  hash=$(jq -cS --arg n "$name" '.containers[$n]' "$CONFIG" | sha256sum | cut -d' ' -f1)
  local dir=$STATE/$name

  if exists "$name" && [ ! -f "$dir/managed" ]; then
    log "a container called $name already exists and wasn't made from this config; leaving it alone"
    failed+=("$name"); return 1
  fi

  if exists "$name" && [ -f "$dir/image" ] && [ "$(cat "$dir/image")" = "$image" ]; then
    if [ -f "$dir/hash" ] && [ "$(cat "$dir/hash")" = "$hash" ]; then
      log "up to date"; return 0
    fi
    log "updating in place"
    if remove_dropped && install_packages && sync_exports; then
      record; log "done"; return 0
    fi
    log "update failed, rebuilding from scratch"
    notify "Rebuilding $name" "Updating it in place failed, so it's being recreated."
  fi

  if rebuild; then
    record; log "done"
  else
    log "failed"; failed+=("$name")
  fi
}

for name in $(jq -r '.containers | keys[]' "$CONFIG"); do
  sync_one
done

# Remove containers this script made that are no longer declared
for dir in "$STATE"/*/; do
  [ -f "$dir/managed" ] || continue
  name=$(basename "$dir")
  jq -e --arg n "$name" '.containers | has($n)' "$CONFIG" >/dev/null && continue
  log "no longer declared, removing"
  if ! exists "$name" || distrobox rm --force "$name"; then
    rm -rf "$dir"
  else
    failed+=("$name")
  fi
done

if [ ${#failed[@]} -gt 0 ]; then
  notify "Distrobox sync failed" "Couldn't update: ${failed[*]}. See: journalctl --user -u distrobox-sync"
  exit 1
fi
