#!/usr/bin/env bash
# Docker Desktop, installed by hand from Docker's website
source "$(dirname "$0")/utilities.sh"
only_on macos

DOCKER_APP=/Applications/Docker.app
DOWNLOAD_PAGE=https://docs.docker.com/desktop/setup/install/mac-install/

until [[ -d "$DOCKER_APP" ]]; do
  require_terminal "Installing Docker Desktop"
  say "Docker Desktop is not installed. Install it (Apple silicon) from $DOWNLOAD_PAGE"
  read -r -p "    Press Enter when it is in /Applications. " _
done
