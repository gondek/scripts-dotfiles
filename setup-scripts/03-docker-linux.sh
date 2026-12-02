#!/usr/bin/env bash
# rootless Docker (Engine, Compose, Buildx) from Docker's apt repo
# Used instead of Ubuntu's `docker.io` package, as that lags behind quite a bit.
# Rootless: the daemon runs as your user, not root, so the docker group (root without a password)
# isn't needed. The system-wide daemon the packages start is turned off.
source "$(dirname "$0")/utilities.sh"
only_on linux

DOCKER_PACKAGES=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  docker-ce-rootless-extras)
ROOTLESS_PREREQUISITES=(uidmap dbus-user-session)
DOCKER_KEY_LOOKUP="https://keyserver.ubuntu.com/pks/lookup?op=index&search=docker%40docker.com&fingerprint=on"

# A docker that isn't Docker's own (like Ubuntu's docker.io) is left as it is
if command -v docker >/dev/null && ! is_apt_installed docker-ce; then
  say "docker is installed, but not from Docker's repo, so this stage is skipped."
  exit 0
fi

apt_install curl gpg jq  # used below

KEY="$APT_KEYRINGS/docker.asc"
SOURCES=/etc/apt/sources.list.d/docker.sources
SOURCES_CONTENT="Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $UBUNTU_CODENAME
Components: stable
Architectures: $ARCH
Signed-By: $KEY"
if [[ ! -s "$KEY" || "$(cat "$SOURCES" 2>/dev/null)" != "$SOURCES_CONTENT" ]]; then
  say "Adding Docker's apt repo"
  # download as the normal user; only installing the file needs root
  curl -fsSL -o "$WORK_DIR/docker.asc" https://download.docker.com/linux/ubuntu/gpg
  # This key signs packages that run as root, so check it against a fingerprint from Docker.
  # GNUPGHOME: gpg reads the file without creating ~/.gnupg
  mkdir -m 700 "$WORK_DIR/gnupg"
  # the fingerprint of each primary key (the fpr line after a pub line), not of its subkeys
  KEY_FINGERPRINTS="$(GNUPGHOME="$WORK_DIR/gnupg" gpg --quiet --show-keys --with-colons \
    "$WORK_DIR/docker.asc" | awk -F: '$1 == "fpr" && prev == "pub" { print $10 } { prev = $1 }')"
  require_terminal "Checking Docker's apt key"
  # Docker's Ubuntu docs no longer show the fingerprint; Ubuntu's keyserver lists it, apart from
  # download.docker.com. It's the "Docker Release (CE deb)" key.
  say "Check the downloaded key against the fingerprint of Docker's \"Docker Release (CE deb)\" key:"
  say "  $DOCKER_KEY_LOOKUP"
  say "  (it's after 'rsa4096/' on the line above that name)"
  while true; do
    if ! read -r -p "    Paste the expected fingerprint (empty to stop): " EXPECTED || [[ -z "$EXPECTED" ]]; then
      say_error "Docker's key wasn't checked, so it wasn't installed."
      exit 1
    fi
    EXPECTED="$(printf '%s' "$EXPECTED" | tr -d ' ' | tr '[:lower:]' '[:upper:]')"
    if grep -qxF "$EXPECTED" <<<"$KEY_FINGERPRINTS"; then
      say "The key matches."
      break
    fi
    say_error "That doesn't match the downloaded key. Try again."
  done
  sudo install -d -m 755 "$APT_KEYRINGS"
  sudo install -m 644 "$WORK_DIR/docker.asc" "$KEY"
  echo "$SOURCES_CONTENT" | sudo tee "$SOURCES" >/dev/null
fi

apt_install ${DOCKER_PACKAGES[@]+"${DOCKER_PACKAGES[@]}"} ${ROOTLESS_PREREQUISITES[@]+"${ROOTLESS_PREREQUISITES[@]}"}

# The packages enable and start the system-wide (root) daemon and its containerd; rootless
# replaces both (it runs its own containerd)
ROOT_DOCKER_UNITS=(docker.socket docker.service containerd.service)
if systemctl is-enabled --quiet "${ROOT_DOCKER_UNITS[@]}" 2>/dev/null \
  || systemctl is-active --quiet "${ROOT_DOCKER_UNITS[@]}"; then
  say "Turning off the system-wide (root) Docker daemon"
  sudo systemctl disable --now "${ROOT_DOCKER_UNITS[@]}"
fi
if [[ -e /var/run/docker.sock ]]; then
  sudo rm -f /var/run/docker.sock
fi

# Published ports (`-p 8080:80`) default to localhost only, so containers aren't reachable from
# the network unless asked for (`-p 0.0.0.0:8080:80`). Rootless ports are opened by a normal
# process, so ufw also applies to them; this is a second layer. Written before the daemon's
# first start, so it starts with it.
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DAEMON_JSON="$CONFIG_HOME/docker/daemon.json"
DAEMON_RESTART=""
if [[ "$(jq -r '.ip // empty' "$DAEMON_JSON" 2>/dev/null || true)" != "127.0.0.1" ]]; then
  say "Making Docker's published ports local-only by default (127.0.0.1)"
  mkdir -p "$(dirname "$DAEMON_JSON")"
  if [[ -f "$DAEMON_JSON" ]]; then
    cp "$DAEMON_JSON" "$WORK_DIR/daemon.json"
  else
    echo '{}' > "$WORK_DIR/daemon.json"
  fi
  # written beside it, then moved in, so a jq failure (like invalid JSON) leaves the original as it is
  jq '.ip = "127.0.0.1"' "$WORK_DIR/daemon.json" > "$WORK_DIR/daemon.json.new"
  mv "$WORK_DIR/daemon.json.new" "$DAEMON_JSON"
  DAEMON_RESTART=1
fi

# The rootless daemon is a systemd user service ($CONFIG_HOME/systemd/user/docker.service). It starts
# when you log in. The setup tool also creates the "rootless" CLI context and switches to it.
if [[ ! -f "$CONFIG_HOME/systemd/user/docker.service" ]]; then
  say "Setting up rootless Docker"
  quietly dockerd-rootless-setuptool.sh install
elif [[ -n "$DAEMON_RESTART" ]]; then
  quietly systemctl --user restart docker.service
fi
# (if the user service was set up some other way, the context may not exist yet)
if ! docker context inspect rootless >/dev/null 2>&1; then
  docker context create rootless --description "Rootless mode" \
    --docker "host=unix://$XDG_RUNTIME_DIR/docker.sock" >/dev/null
fi
if [[ "$(docker context show)" != rootless ]]; then
  say "Switching the docker CLI to the rootless daemon"
  docker context use rootless >/dev/null
fi

if id -nG "$USER" | tr ' ' '\n' | grep -x docker >/dev/null; then
  say "$USER is in the docker group, which rootless Docker doesn't need. To leave it (it gives"
  say "  root without a password): sudo gpasswd -d $USER docker, then log out and back in."
fi
