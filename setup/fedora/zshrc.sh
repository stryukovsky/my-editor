# If you come from bash you might have to change your $PATH.
export PATH=$HOME/bin:$HOME/.local/bin:/usr/local/bin:$PATH

# Path to your Oh My Zsh installation.
export ZSH="$HOME/.oh-my-zsh"

ZSH_THEME="philips"

zstyle ':omz:update' mode disabled  # disable automatic updates
# zstyle ':omz:update' mode auto      # update automatically without asking
# zstyle ':omz:update' mode reminder  # just remind me to update when it's time

COMPLETION_WAITING_DOTS="%F{yellow}waiting...%f"
# export PYENV_ROOT="$HOME/.pyenv"
# export PATH="$PYENV_ROOT/bin:$PATH"
# eval "$(pyenv init --path)"

plugins=(git docker dnf docker-compose golang pip python rust sbt scala zsh-interactive-cd)

source $ZSH/oh-my-zsh.sh

# User configuration

# export MANPATH="/usr/local/man:$MANPATH"

# You may need to manually set your language environment
# export LANG=en_US.UTF-8

# Preferred editor for local and remote sessions
if [[ -n $NVIM && -n $NVIM_EDITOR_BIN ]]; then
  # Preserve EDITOR/VISUAL inherited from the parent Neovim.
  :
elif [[ -n $SSH_CONNECTION ]]; then
  export EDITOR='vim'
else
  export EDITOR='nvim'
fi

# Compilation flags
export ARCHFLAGS="-arch $(uname -m)"

export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion

. "$HOME/.cargo/env"            # Cargo: For sh/bash/zsh/ash/dash/pdksh

export PATH="$PATH:$HOME/Tools/" # Coursier binary is stored here
export PATH="$PATH:$HOME/.local/share/coursier/bin/" # Coursier binary is stored here
export GOPATH="$HOME/go"
export GOBIN="$GOPATH/bin/"
export PATH="$PATH:$GOPATH:$GOBIN"
export PATH="$PATH:$HOME/.foundry/bin"

export SDKMAN_DIR="$HOME/.sdkman"
[[ -s "$HOME/.sdkman/bin/sdkman-init.sh" ]] && source "$HOME/.sdkman/bin/sdkman-init.sh"
#
# Set up fzf key bindings and fuzzy completion
source <(fzf --zsh)
export FZF_DEFAULT_OPTS='--height 40% --tmux center,40% --layout reverse --border top'

alias ls="lsd -lah"
alias top="btop"
alias ff="ranger"
alias mc="ranger"
alias o="xdg-open"

# LSD reads filename colors from LS_COLORS and metadata colors from colors.yaml.
function lsd() {
    local wheat_names='fi=38;2;93;81;64:di=1;38;2;140;106;27:ln=38;2;97;131;187:or=38;2;229;57;53:mi=38;2;229;57;53:ex=38;2;74;92;58'
    LS_COLORS="${LS_COLORS:+$LS_COLORS:}$wheat_names" command lsd "$@"
}

# opencode
export PATH=/home/dmitry/.opencode/bin:$PATH

function start_vllm() {
    # Set the path to the virtual environment and the launch script
    VLLM_DIR="$HOME/vllm"
    LAUNCH_SCRIPT="$VLLM_DIR/launch.sh"

    # Check if the virtual environment directory exists
    if [ ! -d "$VLLM_DIR" ]; then
        echo "Error: Virtual environment directory not found at $VLLM_DIR" >&2
        return 1
    fi

    # Check if the activation script exists
    if [ ! -f "$VLLM_DIR/.venv/bin/activate" ]; then
        echo "Error: Virtual environment activation script not found" >&2
        return 1
    fi

    # Check if the launch script exists
    if [ ! -f "$LAUNCH_SCRIPT" ]; then
        echo "Error: Launch script not found at $LAUNCH_SCRIPT" >&2
        return 1
    fi

    # Activate the virtual environment
    source "$VLLM_DIR/.venv/bin/activate"
    echo "Activated venv: $VLLM_DIR"

    # Execute the launch script
    echo "Executing launch script: $LAUNCH_SCRIPT"
    bash "$LAUNCH_SCRIPT"
}

function vpn_on_hiddify() {
    export http_proxy="http://127.0.0.1:12334"
    export https_proxy="http://127.0.0.1:12334"
    export HTTP_PROXY="http://127.0.0.1:12334"
    export HTTPS_PROXY="http://127.0.0.1:12334"
}

function vpn() {
    vpn_on_hiddify 
}

function vpn_off_hiddify() {
    unset http_proxy
    unset https_proxy
    unset HTTP_PROXY
    unset HTTPS_PROXY
}

alias activ="source .venv/bin/activate"

export COURSIER_BIN_DIR="$HOME/Tools/coursier/bin"
export PATH="$COURSIER_BIN_DIR:$PATH"

# Use the first executable Neovim installation.
unalias nvim vim 2>/dev/null
function nvim() {
    local candidate
    local -a candidates=(
        "$HOME/AppImages/nvim.appimage" # GearLever installation
        "$HOME/.config/nvim/bin/nvim.appimage"
        /usr/local/bin/nvim
    )
    for candidate in "${candidates[@]}"; do
        if [[ -f "$candidate" && -x "$candidate" ]]; then
            "$candidate" "$@"
            return $?
        fi
    done
    print -u2 -- "no neovim found"
    return 127
}

function vim() {
    nvim "$@"
}

export PATH="~/.config/nvim/bin:$PATH"

# Pick an installed app. The launch command is left on the prompt; Enter runs it here.
runapp() {
  local cmd
  cmd=$(python3 "$HOME/.config/nvim/setup/fedora/runapp.py") || return
  [[ -n $cmd ]] && print -z -- "$cmd"
}

# Pick an installed app and edit its user-local .desktop file.
configureapp() {
  local desktop_file
  desktop_file=$(python3 "$HOME/.config/nvim/setup/fedora/runapp.py" --path) || return
  local -a editor
  editor=("${(@Q)${(z)${EDITOR:-nvim}}}")
  [[ -n $desktop_file ]] && "${editor[@]}" "$desktop_file"
}

# Pick an installed app and confirm deletion of its .desktop entry.
delapp() {
  python3 "$HOME/.config/nvim/setup/fedora/runapp.py" --delete
}

# Guarantee global git hooks stay disabled in every new shell
git config --global core.hooksPath /dev/null
export GIT_CONFIG_COUNT=1
export GIT_CONFIG_KEY_0=core.hooksPath
export GIT_CONFIG_VALUE_0=/dev/null

killport() {
  if [[ $# != 1 || $1 != <1-65535> ]]; then
    print -u2 "Usage: killport <port>"
    return 1
  fi

  local -a pids
  pids=("${(@f)$(lsof -tiTCP:"$1" -sTCP:LISTEN)}")
  pids=(${pids:#})
  if (( ! ${#pids} )); then
    print "No process listening on port $1"
    return 0
  fi
 
  kill -- "${pids[@]}"
}

loadenv() {
    set -a && source .env && set +a
}

update_all(){
    python ~/.config/nvim/setup/fedora/update/update-all.py --run
}

# Edit pending commands in the parent Neovim instance.
[[ -r "$HOME/.config/nvim/setup/common_tools/zsh/command-editor.zsh" ]] && source "$HOME/.config/nvim/setup/common_tools/zsh/command-editor.zsh"

export SUDO_EDITOR=nvim
export PATH="$PATH:$HOME/Tools/liquibase"
export PATH="$HOME/.local/share/solana/install/active_release/bin:$PATH"
if [ -d "$HOME/.elan" ]; then
    source "$HOME/.elan/env"
fi
