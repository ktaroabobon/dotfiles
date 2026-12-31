#!/bin/zsh

echo "Start link.sh"

if [ "$(uname)" != "Darwin" ]; then
  echo "This script is only for macOS"
  exit 1
fi

SCRIPT_DIR=$(
  cd $(dirname $0)
  pwd
)

# ホーム直下にリンクするドットファイル/ドットディレクトリ。
# .codex は実マシン側に動的データ (sessions/, history.jsonl, sqlite, 認証情報 等) を
# 持つため、ここではディレクトリ単位でリンクせず、後段で個別リンクする。
# .claude は専用のリポジトリが管理する。以前の動的データが残っていてもリンクしない。
# .zsh も同様に個別リンクする（理由は下記）。
# .config / .local はほかのアプリの実データも入るため、管理対象のファイルだけを後段で個別リンクする。
for dotfile in "${SCRIPT_DIR}"/.??*; do
  [[ "$dotfile" == "${SCRIPT_DIR}/.git" ]] && continue
  [[ "$dotfile" == "${SCRIPT_DIR}/.DS_Store" ]] && continue
  [[ "$dotfile" == "${SCRIPT_DIR}/.claude" ]] && continue
  [[ "$dotfile" == "${SCRIPT_DIR}/.codex" ]] && continue
  [[ "$dotfile" == "${SCRIPT_DIR}/.zsh" ]] && continue
  [[ "$dotfile" == "${SCRIPT_DIR}/.config" ]] && continue
  [[ "$dotfile" == "${SCRIPT_DIR}/.local" ]] && continue

  ln -fnsv "$dotfile" "$HOME"
done

# ~/.zsh は実ディレクトリとして作り、中身を個別にリンクする。
# ディレクトリごとリンクすると ~/.zsh が darwin/.zsh へのシンボリックリンクに
# なり、後段の shared のリンクがそれを辿って *リポジトリの中* に作られてしまう。
mkdir -p "$HOME/.zsh"

# darwin 固有のスクリプト
for f in "${SCRIPT_DIR}"/.zsh/*; do
  [ -e "$f" ] && ln -fnsv "$f" "$HOME/.zsh/$(basename "$f")"
done

# 共有スクリプト（プラットフォーム非依存）
SHARED_DIR="$(cd "${SCRIPT_DIR}/../shared" && pwd)"
if [ -d "$SHARED_DIR" ]; then
  for shared in "$SHARED_DIR"/*; do
    [ -e "$shared" ] && ln -fnsv "$shared" "$HOME/.zsh/$(basename "$shared")"
  done
fi

# リポジトリから消したファイルを指していたリンクを片付ける（リンク切れを残さない）。
# ~/.claude は専用のリポジトリの clone なので、以前のリンクが置き換えていたファイルは
# そのリポジトリの内容に戻す。リンクだったパスだけを戻し、手元の変更には触れない。
find "$HOME/.claude" "$HOME/.codex" "$HOME/.gemini" -maxdepth 2 -type l -lname "${SCRIPT_DIR}/*" ! -exec test -e {} \; -print 2>/dev/null |
  while IFS= read -r link; do
    rm -v "$link"
    rel="${link#"$HOME"/.claude/}"
    if [ "$rel" != "$link" ] && [ -e "$HOME/.claude/.git" ] && [ -n "$(git -C "$HOME/.claude" ls-files -- "$rel")" ]; then
      git -C "$HOME/.claude" restore -- "$rel" && echo "~/.claude/$rel を ~/.claude のリポジトリの内容に戻しました"
    fi
  done

# 共通の原則は ~/.claude/PRINCIPLES.md に 1 つだけ置き、Codex と Gemini CLI にも同じファイルを読ませる。
# 手元で書いた実ファイルは上書きしない。
PRINCIPLES="$HOME/.claude/PRINCIPLES.md"
if [ -f "$PRINCIPLES" ]; then
  for f in .codex/AGENTS.md .gemini/GEMINI.md; do
    if [ -e "$HOME/$f" ] && [ ! -L "$HOME/$f" ]; then
      echo "~/$f が実ファイルなのでリンクしません。中身を ~/.claude/PRINCIPLES.md へ移してから消してください"
      continue
    fi
    mkdir -p "$(dirname "$HOME/$f")"
    ln -fnsv "$PRINCIPLES" "$HOME/$f"
  done
else
  echo "~/.claude/PRINCIPLES.md が無いので、Codex と Gemini CLI の共通の原則をリンクしません。~/.claude のリポジトリを clone か pull してから、もう一度 make link を実行してください"
fi

# Codex 設定の個別リンク。
# $HOME/.codex/ は実体ディレクトリのまま残し、管理対象だけシンボリックリンクに差し替える。
# auth.json などの認証情報やセッション/ログ系は管理対象外。
CODEX_SRC="${SCRIPT_DIR}/.codex"
if [ -d "$CODEX_SRC" ]; then
  mkdir -p "$HOME/.codex/rules"

  # ルート直下のファイル
  for f in config.toml; do
    [ -f "$CODEX_SRC/$f" ] && ln -fnsv "$CODEX_SRC/$f" "$HOME/.codex/$f"
  done

  # rules/ 配下のファイル
  for rule in "$CODEX_SRC/rules"/*; do
    [ -e "$rule" ] && ln -fnsv "$rule" "$HOME/.codex/rules/$(basename "$rule")"
  done
fi

# ~/.config 配下(herdr / Ghostty など)の個別リンク。
# ~/.config/<app>/ は実体ディレクトリのまま残し、管理対象のファイルだけを差し替える。
if [ -d "${SCRIPT_DIR}/.config" ]; then
  find "${SCRIPT_DIR}/.config" -type f ! -name .DS_Store | while read -r f; do
    rel="${f#${SCRIPT_DIR}/}"
    mkdir -p "$HOME/$(dirname "$rel")"
    ln -fnsv "$f" "$HOME/$rel"
  done
fi

# ~/.local/bin 配下の自作スクリプト(herdr-lanes など)
if [ -d "${SCRIPT_DIR}/.local/bin" ]; then
  mkdir -p "$HOME/.local/bin"
  for f in "${SCRIPT_DIR}/.local/bin"/*; do
    [ -f "$f" ] && ln -fnsv "$f" "$HOME/.local/bin/$(basename "$f")"
  done
fi

# 場所ごとにアカウント(gh / claude / aws の設定)を切り替えるラッパー。
# ~/.local/profile-bin は実体ディレクトリとして作り、本体とコマンドごとの後処理(_ で始まる
# ファイル)だけをリポジトリへリンクする。包むコマンドは本体への相対リンクにするので、
# リポジトリの中にはリンクを作らない。
PROFILE_BIN_SRC="${SCRIPT_DIR}/.local/profile-bin"
if [ -f "$PROFILE_BIN_SRC/_profile-wrapper" ]; then
  mkdir -p "$HOME/.local/profile-bin"
  for f in "$PROFILE_BIN_SRC"/_*; do
    [ -f "$f" ] && ln -fnsv "$f" "$HOME/.local/profile-bin/$(basename "$f")"
  done
  while IFS= read -r tool; do
    case "$tool" in
      '' | '#'*) continue ;;
    esac
    ln -fnsv _profile-wrapper "$HOME/.local/profile-bin/$tool"
  done < "$PROFILE_BIN_SRC/tools"
fi

echo "End link.sh"
echo "----------------------------------------"
