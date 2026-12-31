#!/usr/bin/env bash
# .bin/darwin/link.sh が張ったシンボリックリンクを検証する。
#
# `ls -la` はリンク切れでも成功してしまうため、
#   1. シンボリックリンクであること
#   2. リンク先がリポジトリ内の想定ファイルであること
#   3. リンク切れでないこと
# を個別に確認する。link.sh の対象はリポジトリの中身から導出するので、
# 管理対象を増やしてもこのスクリプトを直す必要はない。

set -uo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
DARWIN_DIR="$REPO_ROOT/.bin/darwin"
SHARED_DIR="$REPO_ROOT/.bin/shared"

status=0

check() {
  local link="$1" expected="$2"

  if [ ! -L "$link" ]; then
    echo "❌ $link がシンボリックリンクではありません"
    status=1
    return
  fi

  local actual
  actual=$(readlink "$link")
  if [ "$actual" != "$expected" ]; then
    echo "❌ $link -> $actual (期待: $expected)"
    status=1
    return
  fi

  if [ ! -e "$link" ]; then
    echo "❌ $link はリンク切れです -> $actual"
    status=1
    return
  fi

  echo "✅ $link -> $actual"
}

echo "--- ホーム直下のドットファイル ---"
# .codex / .zsh / .config / .local はディレクトリごとではなく中身を個別にリンクする。.claude は専用のリポジトリが管理する
for f in "$DARWIN_DIR"/.??*; do
  base=$(basename "$f")
  case "$base" in
    .git | .DS_Store | .claude | .codex | .zsh | .config | .local) continue ;;
  esac
  check "$HOME/$base" "$f"
done

echo
echo "--- ~/.zsh (darwin/.zsh + プラットフォーム非依存の shared/) ---"
for f in "$DARWIN_DIR"/.zsh/* "$SHARED_DIR"/*; do
  [ -e "$f" ] || continue
  check "$HOME/.zsh/$(basename "$f")" "$f"
done

echo
echo "--- 共通の原則 (~/.claude/PRINCIPLES.md) ---"
if [ -f "$HOME/.claude/PRINCIPLES.md" ]; then
  for f in .codex/AGENTS.md .gemini/GEMINI.md; do
    # 手元で書いた実ファイルには link.sh が触らない
    [ -e "$HOME/$f" ] && [ ! -L "$HOME/$f" ] && continue
    check "$HOME/$f" "$HOME/.claude/PRINCIPLES.md"
  done
else
  echo "~/.claude/PRINCIPLES.md が無いので確認しません"
fi

echo
echo "--- ~/.codex ---"
if [ -f "$DARWIN_DIR/.codex/config.toml" ]; then
  check "$HOME/.codex/config.toml" "$DARWIN_DIR/.codex/config.toml"
fi
for f in "$DARWIN_DIR/.codex/rules"/*; do
  [ -e "$f" ] || continue
  check "$HOME/.codex/rules/$(basename "$f")" "$f"
done

echo
echo "--- ~/.config (herdr / Ghostty など) ---"
if [ -d "$DARWIN_DIR/.config" ]; then
  while IFS= read -r f; do
    check "$HOME/${f#"$DARWIN_DIR"/}" "$f"
  done < <(find "$DARWIN_DIR/.config" -type f ! -name .DS_Store)
fi

echo
echo "--- ~/.local/bin ---"
for f in "$DARWIN_DIR/.local/bin"/*; do
  [ -f "$f" ] || continue
  check "$HOME/.local/bin/$(basename "$f")" "$f"
done

echo
echo "--- ~/.local/profile-bin ---"
PROFILE_BIN_SRC="$DARWIN_DIR/.local/profile-bin"
if [ -f "$PROFILE_BIN_SRC/_profile-wrapper" ]; then
  for f in "$PROFILE_BIN_SRC"/_*; do
    [ -f "$f" ] || continue
    check "$HOME/.local/profile-bin/$(basename "$f")" "$f"
  done
  while IFS= read -r tool; do
    case "$tool" in
      '' | '#'*) continue ;;
    esac
    check "$HOME/.local/profile-bin/$tool" "_profile-wrapper"
  done < "$PROFILE_BIN_SRC/tools"
fi

echo
echo "--- リンク切れの総ざらい ---"
# リポジトリ側のファイル名を変えたとき、無音で壊れるのを防ぐ
dangling=$(find "$HOME/.zsh" "$HOME/.claude" "$HOME/.codex" "$HOME/.gemini" "$HOME/.local/profile-bin" \
  -maxdepth 2 -type l ! -exec test -e {} \; -print 2>/dev/null)
if [ -n "$dangling" ]; then
  echo "❌ リンク切れがあります:"
  echo "$dangling"
  status=1
else
  echo "✅ リンク切れなし"
fi

exit $status
