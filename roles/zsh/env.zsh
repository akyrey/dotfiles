export ENV=development
export TERM=xterm-256color
export SHELL=zsh
export EDITOR="/usr/local/bin/nvim"
export VISUAL="/usr/local/bin/nvim"
# export SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/ssh-agent.socket"
# Bitwarden SSH agent: the App Store build on macOS keeps its socket in the app container
for bitwarden_sock in \
  "$HOME/.bitwarden-ssh-agent.sock" \
  "$HOME/Library/Containers/com.bitwarden.desktop/Data/.bitwarden-ssh-agent.sock"; do
  if [[ -S "$bitwarden_sock" ]]; then
    export SSH_AUTH_SOCK="$bitwarden_sock"
    break
  fi
done
unset bitwarden_sock
export XDG_CONFIG_HOME=$HOME/.config
export GPG_TTY=$(tty)
export ANDROID_HOME=$HOME/Library/Android/sdk
# Path to install go app and libraries
export GOPATH=$HOME/go
export DOCKER_BUILDKIT=1
export JAVA_HOME="$(/usr/libexec/java_home)"
