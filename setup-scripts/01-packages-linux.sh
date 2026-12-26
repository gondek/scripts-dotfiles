#!/usr/bin/env bash
# general apt packages
source "$(dirname "$0")/utilities.sh"
only_on linux

APT_PACKAGES=(
  ack
  audacity
  baobab  # disk usage viewer
  bat  # cat with syntax highlighting
  catfish  # file search
  curl
  ffmpeg
  file-roller  # archive manager (zip, tar, ...)
  fzf  # fuzzy finder for the terminal
  gcc
  ghostty
  gimp
  git
  gnome-disk-utility
  gvfs-backends  # phones (MTP), SMB and SFTP in Thunar
  handbrake  # video converter
  heif-gdk-pixbuf  # AVIF and HEIC images in GTK apps, like Ristretto
  htop
  jq
  libheif-plugin-libde265  # the decoder HEIC (iPhone photos) needs
  libreoffice
  mate-calc
  menulibre  # application menu editor
  mousepad  # minimal text editor
  pavucontrol  # volume control and audio devices
  ristretto  # image viewer
  silversearcher-ag  # ag: alternative to grep/ack
  simple-scan  # document scanner
  socat  # relay data between sockets, ports, files, ...
  software-properties-gtk
  sound-juicer  # CD ripper
  system-config-printer
  thunar-archive-plugin  # extract/compress in Thunar's right-click menu, using file-roller
  transmission
  vlc
  webp-pixbuf-loader  # WebP images in GTK apps
  wget
  xclip  # clipboard access from the command line
  xfce4-clipman-plugin  # clipboard history (Super+V)
  xfce4-places-plugin  # panel menu of folders and drives
  xfce4-taskmanager
  xournal  # handwritten notes and PDF annotation
)

apt_install ${APT_PACKAGES[@]+"${APT_PACKAGES[@]}"}
