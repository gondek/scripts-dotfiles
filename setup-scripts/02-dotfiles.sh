#!/usr/bin/env bash
# copy the listed files from dotfiles/ into ~, only where the file doesn't exist yet
source "$(dirname "$0")/utilities.sh"

# Paths relative to dotfiles/ and ~. Only these are copied, so stray files (like .DS_Store) aren't.
DOTFILES=(
  .gitconfig
  .config/git/ignore
  .config/fish/config.fish
  .config/fish/functions/com.fish
  .config/fish/functions/fish_title.fish
  .config/fish/functions/ga.fish
  .config/fish/functions/rr.fish
  .config/zed/keymap.json
  .config/zed/settings.json
)
if [[ "$OS" == linux ]]; then
  DOTFILES+=(
    .config/ghostty/config.ghostty
    .local/share/xfce4/helpers/ghostty.desktop  # lets XFCE use Ghostty as the default terminal
  )
fi

# A file that already exists is never changed, so local edits are safe. To take the repo's
# version, compare the two files and merge them by hand, or delete ~/<file> and run this again.
for rel in ${DOTFILES[@]+"${DOTFILES[@]}"}; do
  src="$REPO_DIR/dotfiles/$rel"
  dest="$HOME/$rel"
  if [[ -e "$dest" || -L "$dest" ]]; then
    if ! cmp -s "$src" "$dest"; then
      say "Skipping ~/$rel: it exists and is different from the repo's version"
    fi
    continue
  fi
  say "Adding ~/$rel"
  mkdir -p "$(dirname "$dest")"
  cp "$src" "$dest"
done
