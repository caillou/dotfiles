#!/usr/bin/env bats
#
# The container runtime's files: which one under ~/.colima chezmoi owns, what
# Colima finds in it, and docker's plugin link. Neither of the two runs here.

setup() {
  load helpers
  isolate_home
  chezmoi_config false false false
}

# template_json -> the template as chezmoi reads it, for jq
template_json() {
  render '{{ include "dot_colima/_templates/default.yaml" | fromYaml | toJson }}'
}

# Catches a `chezmoi add ~/.colima`: every plain start rewrites colima.yaml,
# and the next apply would stop at it.
@test "Colima's template is the only managed file under ~/.colima" {
  for managed in true false; do
    chezmoi_config "$managed" false false
    run chezmoi --config "$CHEZMOI_CONFIG" --source "$REPO_ROOT" \
      --destination "$HOME" managed --include files
    [ "$status" -eq 0 ]
    [ "$(grep '^\.colima/' <<<"$output")" = '.colima/_templates/default.yaml' ]
  done
}

# Catches a key trimmed because it only repeats Colima's default: without the
# key Colima uses an empty value. The list is the default file of 0.10.3, the
# one the template links to.
@test "the template has every key of Colima's default file" {
  local keys key
  keys="$(template_json | jq -r 'paths | select(all(type == "string")) | join(".")')"
  for key in \
    cpu disk memory arch runtime modelRunner hostname autoActivate \
    kubernetes.enabled kubernetes.version kubernetes.k3sArgs kubernetes.port \
    network.address network.mode network.interface network.preferredRoute \
    network.dns network.dnsHosts.host.docker.internal network.hostAddresses \
    network.gatewayAddress \
    forwardAgent docker vmType portForwarder rosetta binfmt \
    nestedVirtualization mountType mountInotify cpuType provision sshConfig \
    sshPort mounts diskImage forceDiskImage rootDisk env; do
    if ! grep -qxF "$key" <<<"$keys"; then
      echo "the template lacks: $key" >&2
      return 1
    fi
  done
}

# Catches a refresh from a newer default file that drops this repo's values.
# Colima starts without an error on most of those defaults.
@test "the template keeps the values that differ from Colima's defaults" {
  diff - <(template_json | jq '{docker, mounts, mountType, rosetta, runtime, sshConfig, vmType,
    bigger: (.cpu > 2 and .memory > 2)}' --sort-keys --compact-output) <<'JSON'
{"bigger":true,"docker":{"features":{"buildkit":true,"containerd-snapshotter":false}},"mountType":"virtiofs","mounts":[],"rosetta":true,"runtime":"docker","sshConfig":false,"vmType":"vz"}
JSON
}

# Catches an `exact_` folder or a `chezmoi add ~/.docker`: the login in
# config.json and the plugins other tools link belong to this Mac.
@test "the buildx link replaces Docker Desktop's and nothing else in ~/.docker" {
  local plugins="$HOME/.docker/cli-plugins"
  mkdir -p "$plugins"
  echo '{"auths":{}}' >"$HOME/.docker/config.json"
  ln -s /Applications/Docker.app/buildx "$plugins/docker-buildx"
  ln -s /Applications/Docker.app/scout "$plugins/docker-scout"

  run chezmoi --config "$CHEZMOI_CONFIG" --source "$REPO_ROOT" \
    --destination "$HOME" apply --exclude scripts "$HOME/.docker" </dev/null
  [ "$status" -eq 0 ]
  [ "$(readlink "$plugins/docker-buildx")" = /opt/homebrew/opt/docker-buildx/bin/docker-buildx ]
  [ "$(readlink "$plugins/docker-scout")" = /Applications/Docker.app/scout ]
  [ "$(cat "$HOME/.docker/config.json")" = '{"auths":{}}' ]
}
