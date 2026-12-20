#!/usr/bin/env bash
# per-machine SSH key (passphrase required), also used for git commit signing
source "$(dirname "$0")/utilities.sh"

SSH_CONFIG="$HOME/.ssh/config"
# Template for a new ~/.ssh/config. Keep the unlocked key in the agent for 4 hours after first use,
# so the passphrase isn't asked for on every use.
SSH_OPTIONS=("AddKeysToAgent 4h")
if [[ "$OS" == macos ]]; then
  # Remember the passphrase in the macOS keychain. UseKeychain is Apple-only, so other ssh
  # builds (like Homebrew's openssh) are told to ignore it rather than reject the file.
  SSH_OPTIONS+=("IgnoreUnknown UseKeychain" "UseKeychain yes")
fi

# key_has_passphrase: whether the key needs a passphrase to open. Stops on any other error
# (like bad file permissions), rather than mistaking it for a passphrase.
key_has_passphrase() {
  local output
  if output="$(ssh-keygen -y -P '' -f "$SSH_KEY" 2>&1)"; then
    return 1
  fi
  if [[ "$output" == *"incorrect passphrase"* ]]; then
    return 0
  fi
  say_error "Couldn't read $SSH_KEY: $output"
  exit 1
}

EMAIL="$(git config --global user.email || true)"
if [[ -z "$EMAIL" ]]; then
  say_error "git has no user.email yet. Run the dotfiles stage first: ./setup.sh dotfiles"
  exit 1
fi

if [[ ! -f "$SSH_KEY" ]]; then
  require_terminal "Creating an SSH key"
  mkdir -p -m 700 "$HOME/.ssh"
  say "Generating a new key for this machine. A passphrase is required."
  # -q: just the passphrase prompts. -a 100: more KDF rounds than the default 16, so each guess
  # at the passphrase of a stolen key file takes longer.
  ssh-keygen -q -t ed25519 -a 100 -C "$MACHINE_NAME" -f "$SSH_KEY"
fi
until key_has_passphrase; do
  require_terminal "Setting the SSH key's passphrase"
  say "$SSH_KEY has no passphrase. Set one now (required)."
  ssh-keygen -p -P '' -f "$SSH_KEY" || true
done

if [[ ! -f "$SSH_KEY.pub" ]]; then
  say_error "$SSH_KEY.pub is missing. Recreate it with: ssh-keygen -y -f $SSH_KEY > $SSH_KEY.pub"
  exit 1
fi

# lets `git log --show-signature` verify commits made with this key
SIGNER="$EMAIL $(cat "$SSH_KEY.pub")"
if ! grep -qxF "$SIGNER" "$HOME/.ssh/allowed_signers" 2>/dev/null; then
  say "Adding the key to ~/.ssh/allowed_signers"
  end_with_newline "$HOME/.ssh/allowed_signers"
  echo "$SIGNER" >> "$HOME/.ssh/allowed_signers"
fi

# Sign commits with this key. This lives in ~/.gitconfig.local (included by ~/.gitconfig), not
# the shared dotfiles, so git only signs once the key above is ready. Paths are absolute
# because git doesn't expand ~ for every signing operation.
GIT_SIGNING=(
  "gpg.format ssh"
  "user.signingkey $SSH_KEY.pub"
  "gpg.ssh.allowedSignersFile $HOME/.ssh/allowed_signers"
  "commit.gpgsign true"
)
for setting in ${GIT_SIGNING[@]+"${GIT_SIGNING[@]}"}; do
  key="${setting%% *}"
  value="${setting#* }"
  if [[ "$(git config --file "$HOME/.gitconfig.local" --get "$key" || true)" != "$value" ]]; then
    say "Setting git's $key to $value in ~/.gitconfig.local"
    git config --file "$HOME/.gitconfig.local" "$key" "$value"
  fi
done

# an existing ~/.ssh/config is never changed
if [[ ! -e "$SSH_CONFIG" && ! -L "$SSH_CONFIG" ]]; then
  require_terminal "Setting up ~/.ssh/config"
  say "There's no ~/.ssh/config. The template is:"
  printf '        %s\n' ${SSH_OPTIONS[@]+"${SSH_OPTIONS[@]}"}
  if ask_yes_no "Create ~/.ssh/config from the template?"; then
    say "Creating ~/.ssh/config"
    printf '%s\n' ${SSH_OPTIONS[@]+"${SSH_OPTIONS[@]}"} > "$WORK_DIR/ssh_config"
    install -m 600 "$WORK_DIR/ssh_config" "$SSH_CONFIG"
  else
    say "Create ~/.ssh/config yourself now (and copy in the keys it uses)."
    until [[ -e "$SSH_CONFIG" ]]; do
      if ! read -r -p "    Press Enter when it's in place. " _; then
        echo
        say_error "Stopped without a ~/.ssh/config. Run this again when you have one: ./setup.sh ssh"
        exit 1
      fi
      if [[ ! -e "$SSH_CONFIG" ]]; then
        say "~/.ssh/config doesn't exist yet."
      fi
    done
  fi
fi

if [[ ! -e "$HOME/.ssh/known_hosts" && ! -L "$HOME/.ssh/known_hosts" ]]; then
  say "Creating ~/.ssh/known_hosts"
  install -m 600 /dev/null "$HOME/.ssh/known_hosts"
fi

# others_can_access <path>: whether the group or other users have any permission on it
others_can_access() {
  [[ -n "$(find "$1" -maxdepth 0 \( -perm -040 -o -perm -020 -o -perm -010 \
    -o -perm -004 -o -perm -002 -o -perm -001 \))" ]]
}

if others_can_access "$HOME/.ssh"; then
  say "Making ~/.ssh accessible only by you"
  chmod 700 "$HOME/.ssh"
fi
for file in "$HOME/.ssh"/* "$HOME/.ssh"/.*; do
  if [[ -f "$file" && ! -L "$file" ]] && others_can_access "$file"; then
    say "Making ~/.ssh/${file##*/} readable and writable only by you"
    chmod 600 "$file"
  fi
done
