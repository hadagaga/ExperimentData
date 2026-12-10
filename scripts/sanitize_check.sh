#!/usr/bin/env bash
#
# 提交前脱敏扫描：命中任何规则即失败（退出码 1）
#
# 用法：
#   scripts/sanitize_check.sh              # 扫描全部受版本控制的文件（含未跟踪但未被忽略的）
#   scripts/sanitize_check.sh --staged      # 只扫描已暂存的文件（pre-commit 钩子用）
#   scripts/sanitize_check.sh --install-hook# 把本脚本装成 .git/hooks/pre-commit
#
# 站点补充清单：仓库根目录的 `.sanitize_extra`（已被 .gitignore 排除，不入库），
# 一行一个字面量。用于拦截通用类别覆盖不到的内容：内部项目或平台代号、
# 平台域名、题目标识的短前缀、口令等。模板见 `.sanitize_extra.example`。
# 通用类别规则见下方 RULES。
#
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 2

SELF="scripts/sanitize_check.sh"
EXTRA_FILE=".sanitize_extra"
MAX_HITS_PER_RULE=8

# 标签 <TAB> 扩展正则
RULES=(
  $'本机绝对路径\t/Users/|/home/[a-z]|[A-Za-z]:\\\\Users\\\\|file:///'
  $'凭据或令牌\t(sk|gho|ghp|ghs|ghu)_[A-Za-z0-9_]{10,}|github_pat_|AKIA[0-9A-Z]{12,}|Bearer [A-Za-z0-9._-]{10,}|[A-Za-z0-9_]*_PAT[=: ]|[Aa]pi[_-]?[Kk]ey|[Pp]assword[=:]|passwd[=:]'
  $'主机名\tMacBook|[a-z0-9-]+\\.local\\b'
  $'内网或主机 IP\t(^|[^0-9.])((10|127)\\.([0-9]{1,3}\\.){2}[0-9]{1,3}|192\\.168\\.([0-9]{1,3}\\.){2}[0-9]{1,3}|172\\.(1[6-9]|2[0-9]|3[01])\\.([0-9]{1,3}\\.){2}[0-9]{1,3})([^0-9.]|$)'
  $'UUID\t[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
  $'私钥\t-----BEGIN [A-Z ]*PRIVATE KEY-----'
)

install_hook() {
  local hook=".git/hooks/pre-commit"
  if [ ! -d .git ]; then
    echo "错误：当前目录不是 git 仓库" >&2
    exit 2
  fi
  cat > "$hook" <<'HOOK'
#!/usr/bin/env bash
exec "$(git rev-parse --show-toplevel)/scripts/sanitize_check.sh" --staged
HOOK
  chmod +x "$hook"
  echo "已安装 pre-commit 钩子：$hook"
}

STAGED=0
for arg in "$@"; do
  case "$arg" in
    --staged) STAGED=1 ;;
    --install-hook) install_hook; exit 0 ;;
    *) echo "未知参数：$arg" >&2; exit 2 ;;
  esac
done

FILES=()
if [ "$STAGED" = "1" ]; then
  while IFS= read -r -d '' f; do FILES+=("$f"); done \
    < <(git diff --cached --name-only -z --diff-filter=ACM 2>/dev/null)
else
  while IFS= read -r -d '' f; do FILES+=("$f"); done \
    < <(git ls-files -z --cached --others --exclude-standard 2>/dev/null)
fi

# 待扫描清单：排除自身、补充清单与二进制/压缩包
TARGETS=()
for f in "${FILES[@]:-}"; do
  [ -z "$f" ] && continue
  case "$f" in
    "$SELF"|"$EXTRA_FILE"|*.zip|*.png|*.jpg|*.jpeg|*.gif|*.pdf) continue ;;
  esac
  [ -f "$f" ] && TARGETS+=("$f")
done

if [ "${#TARGETS[@]}" -eq 0 ]; then
  echo "没有需要扫描的文件。"
  exit 0
fi

fail=0
report() {
  local label="$1"; shift
  local out
  out="$(grep -InE -- "$1" "${TARGETS[@]}" 2>/dev/null | head -n "$MAX_HITS_PER_RULE")"
  if [ -n "$out" ]; then
    fail=1
    printf '\n[命中] %s\n%s\n' "$label" "$out"
  fi
}

for rule in "${RULES[@]}"; do
  report "${rule%%$'\t'*}" "${rule#*$'\t'}"
done

# 站点补充字面量
if [ -f "$EXTRA_FILE" ]; then
  while IFS= read -r lit; do
    case "$lit" in ''|'#'*) continue ;; esac
    report "补充清单：${lit:0:8}…" "$(printf '%s' "$lit" | sed 's/[][\.*^$/]/\\&/g')"
  done < "$EXTRA_FILE"
fi

echo
if [ "$fail" = "1" ]; then
  echo "扫描失败：上面的内容不应出现在公开仓库。改写为占位符后重新提交。"
  echo "若确认是误报（例如确实需要公开的哈希），把它加进 .sanitize_extra 的注释说明，或调整 RULES。"
  exit 1
fi

echo "扫描通过：${#TARGETS[@]} 个文件，未命中任何规则。"
