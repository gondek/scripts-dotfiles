#!/usr/bin/env bash
# Ulauncher, an app launcher like macOS's Spotlight (Ctrl+Space), from its PPA
source "$(dirname "$0")/utilities.sh"
only_on linux

# The PPA's signing key, as listed by Launchpad:
# https://api.launchpad.net/1.0/~agornostal/+archive/ubuntu/ulauncher
KEY_FINGERPRINT=59EBDE772980C381CA13FA59FAF1020699503176

apt_install curl gpg  # used below

KEY="$APT_KEYRINGS/ulauncher.asc"
SOURCES=/etc/apt/sources.list.d/ulauncher.sources
SOURCES_CONTENT="Types: deb
URIs: https://ppa.launchpadcontent.net/agornostal/ulauncher/ubuntu
Suites: $UBUNTU_CODENAME
Components: main
Architectures: $ARCH
Signed-By: $KEY"
if [[ ! -s "$KEY" || "$(cat "$SOURCES" 2>/dev/null)" != "$SOURCES_CONTENT" ]]; then
  say "Adding Ulauncher's PPA"
  # download as the normal user; only installing the file needs root
  curl -fsSL -o "$WORK_DIR/ulauncher.asc" \
    "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x$KEY_FINGERPRINT"
  # This key signs packages that run as root, so it has to be exactly the expected one.
  # GNUPGHOME: gpg reads the file without creating ~/.gnupg
  mkdir -m 700 "$WORK_DIR/gnupg"
  # the fingerprint of each primary key (the fpr line after a pub line), not of its subkeys
  FOUND="$(GNUPGHOME="$WORK_DIR/gnupg" gpg --quiet --show-keys --with-colons \
    "$WORK_DIR/ulauncher.asc" | awk -F: '$1 == "fpr" && prev == "pub" { print $10 } { prev = $1 }')"
  if [[ "$FOUND" != "$KEY_FINGERPRINT" ]]; then
    say_error "The key downloaded for Ulauncher's PPA isn't the expected one, so it wasn't installed."
    exit 1
  fi
  sudo install -d -m 755 "$APT_KEYRINGS"
  sudo install -m 644 "$WORK_DIR/ulauncher.asc" "$KEY"
  echo "$SOURCES_CONTENT" | sudo tee "$SOURCES" >/dev/null
fi

apt_install ulauncher

# Start it at login, in the background: it handles its own shortcut, which is Ctrl+Space by
# default. This is the file that its "Launch at Login" preference writes.
AUTOSTART="$HOME/.config/autostart/ulauncher.desktop"
if [[ ! -e "$AUTOSTART" ]]; then
  say "Setting Ulauncher to start at login. Log out and back in to use Ctrl+Space."
  mkdir -p "$(dirname "$AUTOSTART")"
  sed -e 's/^Exec=.*/& --hide-window/' -e '/^Exec=/a X-GNOME-Autostart-enabled=true' \
    /usr/share/applications/ulauncher.desktop > "$AUTOSTART"
fi
