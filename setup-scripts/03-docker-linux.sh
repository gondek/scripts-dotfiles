#!/usr/bin/env bash
# Docker Engine, Compose, and Buildx from Docker's apt repo
# Used instead of Ubuntu's `docker.io` package, as that lags behind quite a bit
source "$(dirname "$0")/utilities.sh"
only_on linux

DOCKER_PACKAGES=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin)
DOCKER_KEY_LOOKUP="https://keyserver.ubuntu.com/pks/lookup?op=index&search=docker%40docker.com&fingerprint=on"

# Any docker already installed (Docker's or Ubuntu's) is left as it is
if command -v docker >/dev/null; then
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

apt_install ${DOCKER_PACKAGES[@]+"${DOCKER_PACKAGES[@]}"}

# Docker's published ports (`-p 8080:80`) bypass ufw. Default them to localhost only, so
# containers aren't reachable from the network unless asked for (`-p 0.0.0.0:8080:80`).
# (read without sudo: this script installs the file world-readable; if it isn't, it gets rewritten)
DAEMON_JSON=/etc/docker/daemon.json
if [[ "$(jq -r '.ip // empty' "$DAEMON_JSON" 2>/dev/null || true)" != "127.0.0.1" ]]; then
  say "Making Docker's published ports local-only by default (127.0.0.1)"
  if sudo test -f "$DAEMON_JSON"; then
    sudo cat "$DAEMON_JSON" > "$WORK_DIR/daemon.json"
  else
    echo '{}' > "$WORK_DIR/daemon.json"
  fi
  jq '.ip = "127.0.0.1"' "$WORK_DIR/daemon.json" > "$WORK_DIR/daemon.json.new"
  sudo install -d -m 755 /etc/docker
  sudo install -m 644 "$WORK_DIR/daemon.json.new" "$DAEMON_JSON"
  quietly sudo systemctl restart docker
fi

if ! id -nG "$USER" | tr ' ' '\n' | grep -qx docker; then
  say "Adding $USER to the docker group"
  sudo usermod -aG docker "$USER"
  say "Log out and back in to use docker without sudo."
fi
