[[ $- != *i* ]] && return

export PS1='\[\e[1;34m\]\W \[\e[1;36m\]› \[\e[0m\]'

if FZF_PATH="$(command -v fzf)"; [ -x "$FZF_PATH" ]; then
    export FZF_DEFAULT_COMMAND="fd --type f --hidden --exclude .git"
    export FZF_DEFAULT_OPTS_FILE="$HOME/.config/themes/current/fzf.conf"
    export FZF_DEFAULT_OPTS="--border=sharp --prompt='❯ ' --pointer='›' --highlight-line"
    eval "$("$FZF_PATH" --bash)"
fi

alias vim='nvim'
alias ls='ls --color=auto'
alias la='ls -A'
alias ll='ls -l'
alias dot='git --git-dir=$HOME/Projects/dot --work-tree=$HOME'
alias theme="$HOME/.config/themes/theme"

source "$HOME/Documents/pkm/.pkm"
[[ -f ~/.bashrc.local ]] && . ~/.bashrc.local
