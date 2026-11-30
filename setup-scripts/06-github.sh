#!/usr/bin/env bash
# log in to GitHub with gh, check that GitHub has the SSH key, switch this repo to ssh
# The key is added on GitHub by hand (auth and signing), so gh's token never needs the scopes
# to manage SSH keys.
source "$(dirname "$0")/utilities.sh"

KEY_PAGE=https://github.com/settings/ssh/new

if ! command -v gh >/dev/null; then
  say_error "gh is not installed. Run the brew stage first: ./setup.sh brew"
  exit 1
fi
if [[ ! -f "$SSH_KEY.pub" ]]; then
  say_error "No SSH key at $SSH_KEY. Run the ssh stage first: ./setup.sh ssh"
  exit 1
fi
KEY_BODY="$(cut -d' ' -f2 "$SSH_KEY.pub")"

if ! gh auth status -h github.com >/dev/null 2>&1; then
  require_terminal "Logging in to GitHub"
  say "Logging in to GitHub"
  gh auth login -h github.com -p ssh --web --skip-ssh-key
fi

# GitHub's SSH host keys, from GitHub's API (over HTTPS), so the first ssh connection to
# github.com doesn't ask to trust an unknown host
if ! ssh-keygen -F github.com -f "$HOME/.ssh/known_hosts" >/dev/null 2>&1; then
  say "Adding GitHub's SSH host keys to ~/.ssh/known_hosts"
  end_with_newline "$HOME/.ssh/known_hosts"
  gh api meta --jq '.ssh_keys[]' | sed 's/^/github.com /' >> "$HOME/.ssh/known_hosts"
fi

# has_auth_key: whether GitHub accepts this machine's key for ssh. ssh can ask for the passphrase.
# On success GitHub prints a greeting and closes the connection with exit status 1.
has_auth_key() {
  local output
  output="$(ssh -T -o IdentitiesOnly=yes -i "$SSH_KEY" git@github.com 2>&1 || true)"
  [[ "$output" == *"successfully authenticated"* ]]
}

# has_signing_key: whether the key is in this account's public list of signing keys
has_signing_key() {
  local login
  login="$(gh api user --jq .login)"
  gh api "users/$login/ssh_signing_keys" --jq '.[].key' | grep -qF "$KEY_BODY"
}

# ask_to_add_key <type>: show what to add on GitHub, and wait until the user is done
ask_to_add_key() {
  require_terminal "Adding the SSH key on GitHub"
  say "Add this machine's SSH key on GitHub at $KEY_PAGE"
  say "  Key type: $1"
  say "  Title:    $MACHINE_NAME"
  say "  Key:      $(cat "$SSH_KEY.pub")"
  read -r -p "    Press Enter when it is added. " _
}

until has_auth_key; do
  ask_to_add_key "Authentication Key"
done
until has_signing_key; do
  ask_to_add_key "Signing Key"
done

# switch this repo's remote from https to ssh, now that GitHub has the key
ORIGIN="$(git -C "$REPO_DIR" remote get-url origin 2>/dev/null || true)"
if [[ "$ORIGIN" == https://github.com/* ]]; then
  say "Switching this repo's remote to ssh"
  git -C "$REPO_DIR" remote set-url origin "git@github.com:${ORIGIN#https://github.com/}"
fi
