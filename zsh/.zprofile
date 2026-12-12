# Login shell: environment and PATH only. Interactive setup lives in .zshrc.

# Homebrew exists only on the Mac; on Linux packages come from pacman
[[ -x /opt/homebrew/bin/brew ]] && eval "$(/opt/homebrew/bin/brew shellenv)"

export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$PATH"
export MANPATH="$HOME/linux-man/man-pages-6.10:$MANPATH"
export EDITOR="vim"
export HOMEBREW_NO_ANALYTICS=1   # no usage data sent to analytics.brew.sh
# sops on macOS looks in ~/Library/Application Support, not ~/.config
export SOPS_AGE_KEY_FILE="$HOME/.config/sops/age/keys.txt"

# Added by OrbStack: command-line tools and integration
# This won't be added again if you remove it.
source ~/.orbstack/shell/init.zsh 2>/dev/null || :
