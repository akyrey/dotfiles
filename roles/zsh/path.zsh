export PATH="${ASDF_DATA_DIR:-$HOME/.asdf}/shims:$PATH"
export PATH="$PATH:$ZSH/bin"
# Go binaries from `go install` (Go itself comes from asdf)
export PATH="$PATH:$HOME/go/bin"
export PATH="$PATH:$HOME/.dotfiles/bin"
# Rust toolchains (rustup), when installed
export PATH="$PATH:$HOME/.cargo/bin"
