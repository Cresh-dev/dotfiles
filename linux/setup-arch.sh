#!/usr/bin/env bash
# System-level setup for the Arch laptop (i5-8265U, Intel UHD 620 + GeForce MX230, 8 GB).
# Needs sudo; run it from a real terminal. Safe to re-run: every step checks first.
# User configs (stow packages) are not touched here: see README.
#
# Usage: linux/setup-arch.sh [--dry-run]
set -euo pipefail

readonly PACKAGES=(
  intel-ucode                          # CPU microcode (security and stability fixes)
  intel-media-driver vulkan-intel      # VA-API video decoding and Vulkan on the Intel GPU
  lib32-vulkan-intel                   # 32-bit Vulkan for Steam, replaces lib32-nvidia-utils
  zram-generator                       # compressed swap in RAM
  ghostty                              # same terminal as the Mac
  hyprpolkitagent                      # password prompts for GUI apps that need privileges
  wl-clipboard cliphist                # clipboard tools and history
  grim slurp satty                     # screenshots: capture, select area, annotate
  network-manager-applet               # Wi-Fi in the waybar tray
  pacman-contrib ufw                   # paccache and its timer, firewall
  reflector                            # weekly mirror refresh (reflector.timer)
  ripgrep man-pages tldr               # same CLI as the Mac
  clang                                # clangd, the C/C++ server of the clangd-lsp plugin
  qt5-wayland                          # Qt5 apps native on Wayland, not blurry via XWayland
  noto-fonts noto-fonts-emoji          # fallback for non-Latin text and emoji
  fwupd                                # BIOS and firmware updates (Lenovo 81N8)
  fuzzel                               # app launcher and clipboard menu (replaces wofi)
  imv                                  # image viewer, Wayland-native (replaces feh)
  docker docker-compose docker-buildx  # containers, native: no VM as on the Mac
  kubectl helm kind kubectx k9s        # local Kubernetes, same tools as the Mac
)
# nvidia-open supports Turing and newer only: on the Pascal MX230 it never loads.
# From the AUR, through yay
readonly AUR_PACKAGES=(
  freelens-bin                         # Kubernetes GUI (open source fork of Lens)
)
# One tool per job: each of these has a replacement above or a twin that stays
# (google-chrome -> firefox, nano -> vim, wofi -> fuzzel, feh -> imv + hyprpaper).
readonly REPLACED_PACKAGES=(google-chrome nano wofi feh)
readonly NVIDIA_PACKAGES=(nvidia-open-dkms nvidia-settings nvidia-prime nvidia-utils lib32-nvidia-utils)

DRY_RUN=false

log() { printf '\n==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

run() {
  if [[ "$DRY_RUN" == true ]]; then
    printf '[dry-run] %s\n' "$*"
  else
    "$@"
  fi
}

# Write a root-owned file only when its content differs.
put_file() {
  local path="$1" content="$2"
  if [[ -f "$path" ]] && [[ "$(cat "$path")" == "$content" ]]; then
    printf 'unchanged: %s\n' "$path"
    return
  fi
  if [[ "$DRY_RUN" == true ]]; then
    printf '[dry-run] write %s:\n%s\n' "$path" "$content"
  else
    printf '%s\n' "$content" | sudo tee "$path" >/dev/null
    printf 'written: %s\n' "$path"
  fi
}

parse_args() {
  case "${1:-}" in
    "") ;;
    --dry-run) DRY_RUN=true ;;
    -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
    *) die "unknown option: $1 (use --dry-run or --help)" ;;
  esac
}

check_prerequisites() {
  [[ -f /etc/arch-release ]] || die "this script is for Arch Linux"
  [[ $EUID -ne 0 ]] || die "run it as your user, not root: it calls sudo when needed"
  [[ -t 0 ]] || die "run it from a real terminal: sudo and pacman need to ask you things"
  local cmd
  for cmd in supergfxctl mkinitcpio yay; do
    command -v "$cmd" >/dev/null || die "$cmd missing"
  done
}

pacman_color() {
  log "pacman: colored output"
  if grep -q '^#Color$' /etc/pacman.conf; then
    run sudo sed -i 's/^#Color$/Color/' /etc/pacman.conf
  else
    echo "already set"
  fi
}

upgrade_and_install() {
  log "Full upgrade and new packages"
  run sudo pacman -Syu --needed "${PACKAGES[@]}"
  # --needed skips packages already there, even if installed as a dependency: mark them
  # explicit, or the orphan cleanup below would remove them (it happened to pacman-contrib).
  run sudo pacman -D --asexplicit "${PACKAGES[@]}"
  run yay -S --needed "${AUR_PACKAGES[@]}"
}

integrated_gpu_only() {
  log "GPU: Intel only, MX230 powered off"
  # Integrated mode makes supergfxd remove the NVIDIA device from the PCI bus.
  # Written to the config, read at boot: `supergfxctl -m` waits 30 s for a logout and,
  # if none comes, gives up while still exiting 0.
  if grep -q '"mode": "Integrated"' /etc/supergfxd.conf; then
    echo "already Integrated"
  else
    run sudo sed -i -E 's/"mode": "[A-Za-z]+"/"mode": "Integrated"/' /etc/supergfxd.conf
  fi
  # The initramfs must stop loading nvidia before the driver goes away.
  if grep -q '^MODULES=(nvidia nvidia-drm)$' /etc/mkinitcpio.conf; then
    run sudo sed -i 's/^MODULES=(nvidia nvidia-drm)$/MODULES=()/' /etc/mkinitcpio.conf
  fi
  local installed=()
  local p
  for p in "${NVIDIA_PACKAGES[@]}"; do
    pacman -Qq "$p" &>/dev/null && installed+=("$p")
  done
  if ((${#installed[@]})); then
    run sudo pacman -Rns "${installed[@]}"
  else
    echo "NVIDIA packages already removed"
  fi
  # The microcode hook in HOOKS embeds intel-ucode: one rebuild covers both changes.
  run sudo mkinitcpio -P
}

remove_replaced() {
  log "Replaced packages"
  local installed=() p
  for p in "${REPLACED_PACKAGES[@]}"; do
    pacman -Qq "$p" &>/dev/null && installed+=("$p")
  done
  if ((${#installed[@]})); then
    run sudo pacman -Rns "${installed[@]}"
  else
    echo "already removed"
  fi
}

desktop_defaults() {
  log "Desktop: dark theme for GTK4/libadwaita apps, default apps per file type"
  # settings.ini (linux/gtk) covers GTK3; libadwaita apps only read color-scheme.
  run gsettings set org.gnome.desktop.interface color-scheme prefer-dark
  run gsettings set org.gnome.desktop.interface gtk-theme Adwaita-dark
  run gsettings set org.gnome.desktop.interface icon-theme Adwaita
  run gsettings set org.gnome.desktop.interface cursor-theme Adwaita
  run xdg-settings set default-web-browser firefox.desktop
  run xdg-mime default imv.desktop image/png image/jpeg image/gif image/webp image/bmp
  run xdg-mime default org.pwmt.zathura.desktop application/pdf
  run xdg-mime default mpv.desktop video/mp4 video/x-matroska video/webm audio/mpeg audio/flac
  # ranger.desktop needs a terminal: a folder opened from Firefox would not show up.
  run xdg-mime default thunar.desktop inode/directory
}

zram() {
  log "zram: compressed swap, half the RAM, zstd"
  put_file /etc/systemd/zram-generator.conf '[zram0]
zram-size = ram / 2
compression-algorithm = zstd
swap-priority = 100'
  # Values recommended by the Arch wiki for zram: swapping to RAM is cheap, so swap early
  # and read one page at a time.
  put_file /etc/sysctl.d/99-vm-zram-parameters.conf 'vm.swappiness = 180
vm.watermark_boost_factor = 0
vm.watermark_scale_factor = 125
vm.page-cluster = 0'
  run sudo systemctl daemon-reload
  run sudo sysctl --system --quiet
  run sudo systemctl start systemd-zram-setup@zram0.service
}

services() {
  log "Services: clock sync, weekly SSD TRIM, package cache cleanup, mirror refresh, firmware metadata"
  run sudo timedatectl set-ntp true
  run sudo systemctl enable --now fstrim.timer paccache.timer reflector.timer fwupd-refresh.timer
}

containers() {
  log "Docker: started on first use, ports published on localhost only, logs rotated"
  # Docker writes its own iptables rules, which bypass ufw: a "-p 8080:80" would be reachable
  # from the whole Wi-Fi. "ip" makes 127.0.0.1 the default, like expose_ports_to_lan: false
  # in OrbStack on the Mac. Publish on 0.0.0.0 explicitly when a port must be reachable.
  run sudo mkdir -p /etc/docker
  put_file /etc/docker/daemon.json '{
  "ip": "127.0.0.1",
  "log-driver": "json-file",
  "log-opts": { "max-size": "10m", "max-file": "3" }
}'
  # The socket starts dockerd on the first docker command: no RAM used until then.
  run sudo systemctl enable --now docker.socket
  if sudo systemctl is-active --quiet docker.service; then
    run sudo systemctl restart docker.service
  fi
  # docker: run containers without sudo. It is root-equivalent: normal on a personal laptop,
  # never on a shared one. wireshark: capture traffic without running the whole GUI as root.
  local group
  for group in docker wireshark; do
    if id -nG "$USER" | grep -qw "$group"; then
      echo "$USER already in the $group group"
    else
      run sudo usermod -aG "$group" "$USER"
      echo "log out and back in to use the $group group"
    fi
  done
}

snapshots() {
  log "Timeshift: rsync snapshots of / (home excluded), 5 daily and 3 weekly"
  # Timeshift schedules through cron: without cronie running, no snapshot is ever taken.
  run sudo systemctl enable --now cronie.service
  if sudo test -f /etc/timeshift/timeshift.json; then
    echo "already configured (sudo timeshift-gtk to change it)"
  else
    local uuid
    uuid="$(findmnt -no UUID /)"
    put_file /etc/timeshift/timeshift.json "{
  \"backup_device_uuid\" : \"$uuid\",
  \"parent_device_uuid\" : \"\",
  \"do_first_run\" : \"false\",
  \"btrfs_mode\" : \"false\",
  \"include_btrfs_home\" : \"false\",
  \"stop_cron_emails\" : \"true\",
  \"schedule_monthly\" : \"false\",
  \"schedule_weekly\" : \"true\",
  \"schedule_daily\" : \"true\",
  \"schedule_hourly\" : \"false\",
  \"schedule_boot\" : \"false\",
  \"count_monthly\" : \"2\",
  \"count_weekly\" : \"3\",
  \"count_daily\" : \"5\",
  \"count_hourly\" : \"6\",
  \"count_boot\" : \"5\",
  \"exclude\" : [],
  \"exclude-apps\" : []
}"
  fi
  if ! sudo timeshift --list 2>/dev/null | grep -qE '^[0-9]+ +>'; then
    run sudo timeshift --create --comments "first snapshot" --tags O
  else
    echo "snapshots already there"
  fi
}

firewall() {
  log "Firewall: deny incoming, allow outgoing"
  run sudo ufw default deny incoming
  run sudo ufw default allow outgoing
  run sudo ufw --force enable
  run sudo systemctl enable --now ufw.service
}

clean_cache_and_orphans() {
  log "Package cache: keep the last 2 versions, drop uninstalled packages"
  run sudo paccache -rk2
  run sudo paccache -ruk0
  log "Orphans (installed as dependencies, no longer needed)"
  local orphans
  orphans="$(pacman -Qdtq || true)"
  if [[ -z "$orphans" ]]; then
    echo "none"
    return
  fi
  printf '%s\n' "$orphans" | column
  # pacman lists what it will remove and asks [Y/n]: answer n to keep them.
  # shellcheck disable=SC2086 # one package per word is intended
  run sudo pacman -Rns $orphans
}

main() {
  parse_args "$@"
  check_prerequisites
  sudo -v
  pacman_color
  upgrade_and_install
  remove_replaced
  desktop_defaults
  integrated_gpu_only
  # A kernel upgrade removes the running kernel's modules: zram and ufw (netfilter) can't
  # load them until reboot. Stop here; every step is safe to repeat.
  if [[ ! -d "/usr/lib/modules/$(uname -r)" ]]; then
    log "Kernel upgraded to $(pacman -Q linux | cut -d' ' -f2): reboot, then run this script again"
    exit 0
  fi
  zram
  services
  containers
  snapshots
  firewall
  clean_cache_and_orphans
  log "Done. Reboot: the GPU mode, microcode and zram take effect at boot."
}

main "$@"
