#!/usr/bin/env bash
# ~/.claude の管理を ~/.claude のリポジトリに任せた後の link.sh を、一時的な HOME で検証する。
#
# 以前の link.sh は、~/.claude の CLAUDE.md や settings.json をこのリポジトリへのリンクに
# 置き換えていた。そのリンクを外し、~/.claude のリポジトリのファイルに戻すことを確かめる。

set -uo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
LINK="$REPO_ROOT/.bin/darwin/link.sh"
OLD="$REPO_ROOT/.bin/darwin/.claude"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin"
printf '#!/bin/sh\necho Darwin\n' > "$work/bin/uname"
chmod +x "$work/bin/uname"

status=0
check() {
  if [ "$2" = "$3" ]; then
    echo "✅ $1"
  else
    echo "❌ $1（期待: $3 / 実際: $2）"
    status=1
  fi
}

run_link() { HOME="$1" PATH="$work/bin:$PATH" zsh "$LINK" 2>&1; }
is_link() { if [ -L "$1" ]; then echo link; elif [ -e "$1" ]; then echo file; else echo none; fi; }

# ~/.claude のリポジトリを clone 済みで、以前の link.sh のリンクが残っている HOME
home="$work/home"
mkdir -p "$home/.claude/skills/create-issue" "$home/.claude/skills/my-own" "$home/.claude/commands"
echo principles > "$home/.claude/PRINCIPLES.md"
echo from-claude-repo > "$home/.claude/CLAUDE.md"
echo '{}' > "$home/.claude/settings.json"
echo skill > "$home/.claude/skills/create-issue/SKILL.md"
git -C "$home/.claude" init -q
git -C "$home/.claude" add CLAUDE.md PRINCIPLES.md settings.json skills/create-issue
git -C "$home/.claude" -c user.name=t -c user.email=t@example.com commit -qm base
echo '{"edited": true}' > "$home/.claude/settings.json" # リンクではない手元の変更
rm -r "$home/.claude/CLAUDE.md" "$home/.claude/skills/create-issue"
ln -s "$OLD/CLAUDE.md" "$home/.claude/CLAUDE.md"
ln -s "$OLD/skills/create-issue" "$home/.claude/skills/create-issue"
ln -s "$OLD/commands/commit.md" "$home/.claude/commands/commit.md"
mkdir -p "$home/.codex" "$home/.gemini"
ln -s "$REPO_ROOT/.bin/darwin/.codex/AGENTS.md" "$home/.codex/AGENTS.md"

run_link "$home" > "$work/log"
check "CLAUDE.md を ~/.claude のリポジトリのファイルに戻す" "$(is_link "$home/.claude/CLAUDE.md") $(cat "$home/.claude/CLAUDE.md" 2>/dev/null)" "file from-claude-repo"
check "同じ名前のスキルも戻す" "$(is_link "$home/.claude/skills/create-issue") $(cat "$home/.claude/skills/create-issue/SKILL.md" 2>/dev/null)" "file skill"
check "~/.claude のリポジトリに無いリンクは外すだけにする" "$(is_link "$home/.claude/commands/commit.md")" "none"
check "手元の変更を戻さない" "$(cat "$home/.claude/settings.json" 2>/dev/null)" '{"edited": true}'
check "手元のスキルを残す" "$(is_link "$home/.claude/skills/my-own")" "file"
check "Codex の AGENTS.md は .claude の原則を指す" "$(readlink "$home/.codex/AGENTS.md")" "$home/.claude/PRINCIPLES.md"
check "Gemini の GEMINI.md は .claude の原則を指す" "$(readlink "$home/.gemini/GEMINI.md")" "$home/.claude/PRINCIPLES.md"
run_link "$home" > "$work/log2"
check "2 回実行しても変わらない" "$(git -C "$home/.claude" status --porcelain --untracked-files=no)" " M settings.json"

# まだ ~/.claude のリポジトリを clone していない HOME
fresh="$work/fresh"
mkdir -p "$fresh"
run_link "$fresh" > "$work/log3"
check "clone していなければ、手順を表示する" "$(grep -c 'PRINCIPLES.md が無い' "$work/log3")" "1"
check "clone していなければ、~/.claude を作らない" "$(is_link "$fresh/.claude")" "none"
check "clone していなければ、Codex に壊れたリンクを作らない" "$(is_link "$fresh/.codex/AGENTS.md")" "none"

# 手元で書いた AGENTS.md は上書きしない
own="$work/own"
mkdir -p "$own/.claude" "$own/.codex"
echo principles > "$own/.claude/PRINCIPLES.md"
echo mine > "$own/.codex/AGENTS.md"
run_link "$own" > /dev/null
check "手元で書いた AGENTS.md を上書きしない" "$(cat "$own/.codex/AGENTS.md")" "mine"

[ "$status" -eq 0 ] || cat "$work/log"
exit $status
