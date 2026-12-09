#!/usr/bin/env nix-shell
#!nix-shell -i bash -p curl jq

# Bumps sources.json to the latest Floorp release. Run it from anywhere:
#   ./modules/Packages/_floorp/update.sh

set -euo pipefail

dirname="$(dirname "$(readlink -f "$0")")"
currentVersion=$(jq -r .version "$dirname/sources.json")

release=$(curl -fsSL "https://api.github.com/repos/Floorp-Projects/Floorp/releases/latest")
latestVersion=$(jq -r '.tag_name | ltrimstr("v")' <<<"$release")

if [[ "$currentVersion" == "$latestVersion" ]]; then
  echo "Floorp is up-to-date: $currentVersion"
  exit 0
fi

jq '
  {
    version: (.tag_name | ltrimstr("v")),
    sources: (
      .assets
      | map(
          select(.name | (endswith(".tar.xz") or endswith(".dmg")))
          | {url: .browser_download_url, sha256: (.digest | split(":").[1])}
        )
      | map(
          if .url | contains("linux-aarch64") then {key: "aarch64-linux", value: .}
          elif .url | contains("linux-x86_64") then {key: "x86_64-linux", value: .}
          elif .url | contains("macOS-universal") then {key: "aarch64-darwin", value: .}
          else empty end
        )
      | from_entries
    )
  }
' <<<"$release" > "$dirname/sources.json"

echo "Floorp: $currentVersion -> $latestVersion"
