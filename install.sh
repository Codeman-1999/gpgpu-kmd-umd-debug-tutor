#!/usr/bin/env bash
# gpgpu-kmd-umd-debug-tutor 一键安装器
#
#   ./install.sh                  安装到检测到的所有 agent
#   ./install.sh --all            忽略检测，安装到全部 5 个入口
#   ./install.sh --only claude,codex
#   ./install.sh --dry-run        只打印计划，不落盘
#   ./install.sh --link           用符号链接代替拷贝（便于二次开发）
#   ./install.sh --prefix DIR     把全部家目录重定向到 DIR（沙箱/测试用）
#   ./install.sh --status         查看已安装位置
#   ./install.sh --uninstall      按清单卸载
#
# 设计原则：一个内容源（skills/<name>/SKILL.md），各平台只做搬运；
# 平台专属文件（OpenCode agent）在安装时从 SKILL.md 派生，避免多份副本漂移。

set -euo pipefail

SKILL_NAME="gpgpu-kmd-umd-debug-tutor"
COMMAND_NAME="gpgpu-debug"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_SKILL_DIR="$SCRIPT_DIR/skills/$SKILL_NAME"
SRC_SKILL_MD="$SRC_SKILL_DIR/SKILL.md"
SRC_COMMAND="$SCRIPT_DIR/commands/$COMMAND_NAME.md"

# ---------- 可覆盖的家目录 ----------
PREFIX=""
CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
CODEX_DIR="${CODEX_HOME:-$HOME/.codex}"
OPENCODE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
DSH_DIR="${DSH_HOME:-$HOME/.dsh}"

MODE="install"        # install | uninstall | status
LINK_MODE=0
DRY_RUN=0
FORCE_ALL=0
ONLY=""

# ---------- 输出 ----------
if [ -t 1 ]; then
  C_IN=$'\033[36m'; C_OK=$'\033[32m'; C_WARN=$'\033[33m'; C_DIM=$'\033[2m'; C_OFF=$'\033[0m'
else
  C_IN=""; C_OK=""; C_WARN=""; C_DIM=""; C_OFF=""
fi
say()  { printf '%s\n' "$*"; }
info() { printf '%s==>%s %s\n' "$C_IN" "$C_OFF" "$*"; }
ok()   { printf '%s  ok%s %s\n' "$C_OK" "$C_OFF" "$*"; }
warn() { printf '%s  !!%s %s\n' "$C_WARN" "$C_OFF" "$*"; }
die()  { printf '错误：%s\n' "$*" >&2; exit 1; }

usage() {
  sed -n '2,/^set -euo pipefail$/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
  cat <<'EOF'

安装目标（自动探测；--all 强制全部）：
  dsh       $DSH_HOME/skills/<name>/            dst 与 dsh web 共用同一 DSH_HOME
  claude    $CLAUDE_CONFIG_DIR/skills/<name>/   另装 commands/gpgpu-debug.md
  codex     $CODEX_HOME/skills/<name>/
  opencode  $XDG_CONFIG_HOME/opencode/skills/<name>/  另生成 agents/<name>.md

环境变量：CLAUDE_CONFIG_DIR、CODEX_HOME、XDG_CONFIG_HOME、DSH_HOME、DSH_AGENTS_HOME
EOF
}

# ---------- 参数 ----------
while [ $# -gt 0 ]; do
  case "$1" in
    --all)        FORCE_ALL=1 ;;
    --only)       ONLY="${2:-}"; [ -n "$ONLY" ] || die "--only 需要一个逗号分隔的列表"; shift ;;
    --only=*)     ONLY="${1#*=}" ;;
    --link)       LINK_MODE=1 ;;
    --dry-run|-n) DRY_RUN=1 ;;
    --prefix)     PREFIX="${2:-}"; [ -n "$PREFIX" ] || die "--prefix 需要一个目录"; shift ;;
    --prefix=*)   PREFIX="${1#*=}" ;;
    --status)     MODE="status" ;;
    --uninstall)  MODE="uninstall" ;;
    -h|--help)    usage; exit 0 ;;
    *)            die "未知参数：$1（用 --help 查看用法）" ;;
  esac
  shift
done

if [ -n "$PREFIX" ]; then
  PREFIX="$(cd "$PREFIX" 2>/dev/null && pwd || { mkdir -p "$PREFIX" && cd "$PREFIX" && pwd; })"
  CLAUDE_DIR="$PREFIX/.claude"
  CODEX_DIR="$PREFIX/.codex"
  OPENCODE_DIR="$PREFIX/.config/opencode"
  DSH_DIR="$PREFIX/.dsh"
fi

MANIFEST_DIR="${XDG_STATE_HOME:-${PREFIX:-$HOME}/.local/state}/gpgpu-tutor"
MANIFEST="$MANIFEST_DIR/install-manifest.txt"

# ---------- 平台探测 ----------
detect() {
  case "$1" in
    dsh)      [ -d "$DSH_DIR" ] || command -v dsh >/dev/null 2>&1 || command -v dst >/dev/null 2>&1 ;;
    claude)   [ -d "$CLAUDE_DIR" ] || command -v claude >/dev/null 2>&1 ;;
    codex)    [ -d "$CODEX_DIR" ] || command -v codex >/dev/null 2>&1 ;;
    opencode) [ -d "$OPENCODE_DIR" ] || command -v opencode >/dev/null 2>&1 ;;
    *)        return 1 ;;
  esac
}

selected_platforms() {
  if [ -n "$ONLY" ]; then
    printf '%s\n' "$ONLY" | tr ',' '\n' | sed 's/^ *//; s/ *$//' | sed '/^$/d'
    return
  fi
  local p
  for p in dsh claude codex opencode; do
    if [ "$FORCE_ALL" -eq 1 ] || detect "$p"; then printf '%s\n' "$p"; fi
  done
}

# ---------- 基础操作 ----------
run() {
  if [ "$DRY_RUN" -eq 1 ]; then
    printf '%s[计划]%s %s\n' "$C_DIM" "$C_OFF" "$*"
    return 0
  fi
  "$@"
}

backup_if_exists() {
  local path="$1"
  [ -e "$path" ] || [ -L "$path" ] || return 0
  # 已经是我们装的（内容一致）就不折腾
  if [ -f "$path/SKILL.md" ] && cmp -s "$path/SKILL.md" "$SRC_SKILL_MD"; then
    # 复制目录切换成软链接时仍须移开，否则 ln 会把链接放进旧目录。
    if [ "$LINK_MODE" -eq 0 ] || [ -L "$path" ]; then
      return 0
    fi
  fi
  local bak="${path}.bak.$(date +%Y%m%d-%H%M%S)"
  warn "目标已存在，原文件备份到 $bak"
  run mv "$path" "$bak"
}

place_skill_dir() {
  local root="$1"
  local dest="$root/$SKILL_NAME"
  run mkdir -p "$root"
  backup_if_exists "$dest"
  if [ "$LINK_MODE" -eq 1 ]; then
    run ln -sfn "$SRC_SKILL_DIR" "$dest"
  else
    run rm -rf "$dest"
    run mkdir -p "$dest"
    run cp -R "$SRC_SKILL_DIR/." "$dest/"
  fi
  ok "技能 → $dest"
  record "$dest"
}

place_file() {
  local src="$1" dest="$2" label="$3"
  run mkdir -p "$(dirname "$dest")"
  run cp "$src" "$dest"
  ok "$label → $dest"
  record "$dest"
}

# 只剥掉文件开头那段 frontmatter；正文里的 --- 分隔线必须原样保留
strip_frontmatter() {
  awk 'NR==1 && /^---[[:space:]]*$/ {infm=1; next}
       infm==1 && /^---[[:space:]]*$/ {infm=2; next}
       infm!=1 {print}' "$1"
}

gen_opencode_agent() {
  local dest="$1"
  run mkdir -p "$(dirname "$dest")"
  if [ "$DRY_RUN" -eq 0 ]; then
    {
      cat <<EOF
---
description: GPGPU KMD/UMD 中文调试导师：通过跨层事件证据链定位 CUDA case failed、GPU hang、MMU fault 与 Kernel Oops，支持自研 CUDA 兼容栈。
mode: primary
---
EOF
      printf '参考资料基目录：`%s/skills/%s`。下文 references/ 相对路径均从此目录解析，按当前问题读取。\n\n' "$OPENCODE_DIR" "$SKILL_NAME"
      strip_frontmatter "$SRC_SKILL_MD"
    } > "$dest"
  else
    printf '%s[计划]%s 生成 OpenCode agent → %s\n' "$C_DIM" "$C_OFF" "$dest"
  fi
  ok "OpenCode agent → $dest"
  record "$dest"
}

record() {
  [ "$DRY_RUN" -eq 1 ] && return 0
  mkdir -p "$MANIFEST_DIR"
  printf '%s\n' "$1" >> "$MANIFEST.tmp"
}

# ---------- 安装 ----------
install_platform() {
  case "$1" in
    dsh)
      info "dst / dsh web（DSH）"
      place_skill_dir "$DSH_DIR/skills"
      ;;
    claude)
      info "Claude Code"
      place_skill_dir "$CLAUDE_DIR/skills"
      [ -f "$SRC_COMMAND" ] && place_file "$SRC_COMMAND" "$CLAUDE_DIR/commands/$COMMAND_NAME.md" "斜杠命令"
      ;;
    codex)
      info "Codex"
      place_skill_dir "$CODEX_DIR/skills"
      ;;
    opencode)
      info "OpenCode"
      place_skill_dir "$OPENCODE_DIR/skills"
      gen_opencode_agent "$OPENCODE_DIR/agents/$SKILL_NAME.md"
      ;;
    *)
      warn "跳过未知平台：$1"
      ;;
  esac
}

do_install() {
  [ -f "$SRC_SKILL_MD" ] || die "找不到技能正文：$SRC_SKILL_MD"
  if [ "$DRY_RUN" -eq 0 ]; then
    mkdir -p "$MANIFEST_DIR"
    : > "$MANIFEST.tmp"
    # 多次 --only 安装时合并历史清单，避免后一次覆盖前一次
    if [ -f "$MANIFEST" ]; then cat "$MANIFEST" >> "$MANIFEST.tmp"; fi
  fi

  local platforms p count=0
  platforms="$(selected_platforms)"
  if [ -z "$platforms" ]; then
    warn "没有检测到任何 agent。用 --all 强制安装，或 --only 指定平台。"
    exit 2
  fi

  say ""
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    install_platform "$p"
    count=$((count + 1))
    say ""
  done <<EOF
$platforms
EOF

  if [ "$DRY_RUN" -eq 0 ]; then
    sort -u "$MANIFEST.tmp" > "$MANIFEST"
    rm -f "$MANIFEST.tmp"
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    info "计划：$count 个入口（dry-run，未落盘）"
  else
    info "完成：$count 个入口"
  fi
  say "  dst 与 dsh web 共用 DSH_HOME，安装一次两边都生效。"
  say "  清单：$MANIFEST"
  say ""
  say "验证："
  say "  dst / dsh web   → 新开会话，输入「帮我分析这段 dmesg」或 skill 名"
  say "  Claude Code     → /gpgpu-debug 或直接描述故障"
  say "  Codex           → \$gpgpu-kmd-umd-debug-tutor 或描述故障"
  say "  OpenCode        → Tab 切到 gpgpu-kmd-umd-debug-tutor agent"
  say "  详见 README.md"
}

do_status() {
  if [ ! -f "$MANIFEST" ]; then
    say "尚未安装（找不到清单 $MANIFEST）"
    return 0
  fi
  say "已安装位置："
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    if [ -e "$line" ]; then
      printf '  %s✓%s %s\n' "$C_OK" "$C_OFF" "$line"
    else
      printf '  %s✗%s %s（缺失）\n' "$C_WARN" "$C_OFF" "$line"
    fi
  done < "$MANIFEST"
  say ""
  say "清单文件：$MANIFEST"
}

do_uninstall() {
  [ -f "$MANIFEST" ] || { say "没有安装清单，无需卸载"; return 0; }
  info "按清单卸载"
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    if [ -e "$line" ] || [ -L "$line" ]; then
      rm -rf "$line"
      ok "已删除 $line"
    fi
  done < "$MANIFEST"
  rm -f "$MANIFEST"
  say "备份文件（*.bak.*）未删除，需要时手动清理。"
}

case "$MODE" in
  install)   do_install ;;
  status)    do_status ;;
  uninstall) do_uninstall ;;
esac
