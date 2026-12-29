#!/usr/bin/env bash
# .bin/darwin/.zsh/peco.zsh のキー操作が、macOS に最初から入っているコマンドだけで動くことを検証する。
#
# macOS には tac が無く、ls に --time-style も無い。これらに頼ると、CI の Linux では動いても
# 実機では候補が空になる。ここでは PATH を絞り、GNU にしか無いコマンドとオプションを失敗させる。

set -uo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WIDGETS="$REPO_ROOT/.bin/darwin/.zsh/peco.zsh"
ZSH_BIN=$(command -v zsh) || { echo "❌ zsh が見つかりません"; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
bin="$work/bin"
mkdir -p "$bin" "$work/ghq/github.com/me"

for name in awk sed cat git sort xargs; do
  ln -s "$(command -v "$name")" "$bin/$name"
done
# macOS の ls は --time-style を受け付けない
cat > "$bin/ls" <<'SH'
#!/bin/sh
case "$*" in *--time-style*) echo "ls: unrecognized option" >&2; exit 1 ;; esac
exec /bin/ls "$@"
SH
# peco の代わりに、渡された候補を控えて 1 行目を選ぶ
cat > "$bin/peco" <<SH
#!/bin/sh
cat > "$work/candidates"
sed -n 1p "$work/candidates"
SH
cat > "$bin/ghq" <<SH
#!/bin/sh
case "\$1" in
  root) echo "$work/ghq" ;;
  list) for r in old new middle "with space"; do echo "$work/ghq/github.com/me/\$r"; done ;;
esac
SH
chmod +x "$bin/ls" "$bin/peco" "$bin/ghq"
for spec in old:202001010000 middle:202101010000 "with space:202102010000" new:202201010000; do
  mkdir -p "$work/ghq/github.com/me/${spec%%:*}/.git"
  touch -t "${spec##*:}" "$work/ghq/github.com/me/${spec%%:*}/.git"
done

status=0
check() {
  if [ "$2" = "$3" ]; then
    echo "✅ $1"
  else
    echo "❌ $1"
    printf '   期待: %s\n   実際: %s\n' "$3" "$2"
    status=1
  fi
}

run() {
  : > "$work/candidates"
  PATH="$bin" HOME="$work" "$ZSH_BIN" -f -c "
    zle() { :; }; bindkey() { :; }
    source '$WIDGETS'
    LBUFFER=''; BUFFER=''; CURSOR=0
    $1
    print -r -- \"\$BUFFER\"" 2> "$work/stderr"
}

out=$(run 'fc -p; HISTSIZE=100; print -s "echo one"; print -s "echo two"; print -s "echo one"; print -s "echo three"; peco-history-selection')
check "Ctrl-R: 新しい順に、重複を除いて候補を出す" "$(cat "$work/candidates")" $'echo three\necho one\necho two'
check "Ctrl-R: 選んだコマンドを入力欄に入れる" "$out" "echo three"

out=$(run 'peco() { cat > /dev/null; }; BUFFER="git st"; peco-history-selection')
check "Ctrl-R: 選ばずに閉じたら入力欄を変えない" "$out" "git st"

out=$(run 'cdr() { printf "1     /tmp/a\n12    ~/b\n"; }; peco-cdr')
check "Ctrl-E: 番号を除いて候補を出す" "$(cat "$work/candidates")" $'/tmp/a\n~/b'
check "Ctrl-E: 選んだ場所へ移る" "$out" "cd /tmp/a"

out=$(run peco-ghq-look)
check "Ctrl-G: 最近使ったリポジトリから順に候補を出す" "$(cat "$work/candidates")" \
  $'github.com/me/new\ngithub.com/me/with space\ngithub.com/me/middle\ngithub.com/me/old'
check "Ctrl-G: 選んだリポジトリへ移る" "$out" "cd $work/ghq/github.com/me/new"
check "Ctrl-G: エラーを出さない" "$(cat "$work/stderr")" ""

exit $status
