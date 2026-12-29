# peco を使うキー操作。
# macOS に最初から入っているコマンドだけで動かす。tac と ls --time-style は macOS に無く、
# 使うと候補が空になる（test/peco_widgets_test.sh で検証している）。

# Ctrl-R: 履歴を新しい順に出し、選んだコマンドを入力欄に入れる。選ばずに閉じたら入力欄を変えない
function peco-history-selection() {
    local selected="$(fc -lnr 1 | awk '!seen[$0]++' | peco --query "$LBUFFER")"
    if [ -n "$selected" ]; then
        BUFFER=$selected
        CURSOR=$#BUFFER
    fi
    zle reset-prompt
}
zle -N peco-history-selection
bindkey '^R' peco-history-selection

# Ctrl-E: 最近使ったディレクトリへ移る
if [[ -n $(echo ${^fpath}/chpwd_recent_dirs(N)) && -n $(echo ${^fpath}/cdr(N)) ]]; then
    autoload -Uz chpwd_recent_dirs cdr add-zsh-hook
    add-zsh-hook chpwd chpwd_recent_dirs
    zstyle ':completion:*' recent-dirs-insert both
    zstyle ':chpwd:*' recent-dirs-default true
    zstyle ':chpwd:*' recent-dirs-max 1000
    zstyle ':chpwd:*' recent-dirs-file "$HOME/.cache/chpwd-recent-dirs"
fi

function peco-cdr () {
    local selected_dir="$(cdr -l | sed -E 's/^[0-9]+ +//' | peco --prompt="cdr >" --query "$LBUFFER")"
    if [ -n "$selected_dir" ]; then
        BUFFER="cd ${selected_dir}"
        zle accept-line
    fi
}
zle -N peco-cdr
bindkey '^E' peco-cdr

# Ctrl-G: ghq のリポジトリへ移る。.git の更新時刻が新しい順に出す
function peco-ghq-look () {
    zmodload -F zsh/stat b:zstat
    local dir root name selected
    local -a roots mtime rows
    local -A path_of
    roots=(${(f)"$(ghq root --all)"})
    for dir in ${(f)"$(ghq list --full-path)"}; do
        name=$dir
        for root in $roots; do name=${name#$root/}; done
        mtime=(0)
        zstat -A mtime +mtime -- "$dir/.git" 2>/dev/null || mtime=(0)
        path_of[$name]=$dir
        rows+=("$mtime[1] $name")
    done
    # (On) は数値を含む順序の逆順。先頭の更新時刻で並べ、時刻を除いて渡す
    selected="$(print -rl -- ${${(On)rows}#* } | peco --prompt="cd-ghq >" --query "$LBUFFER")"
    if [ -n "$selected" ]; then
        BUFFER="cd ${(q)path_of[$selected]}"
        zle accept-line
    fi
}
zle -N peco-ghq-look
bindkey '^G' peco-ghq-look
