#!/bin/sh
# 部署后的 DSH 工具冒烟。在 DSH UI 的 Bash 里跑，或 kubectl exec 进主容器跑。
# 硬失败（exit 1）：工具缺失、Office/Node 库加载失败、bwrap 不可用。
# 软警告（WARN）：外网 egress、未配置的 token/浏览器/邮件，不影响工具层判定。
set -eu

fail() {
  echo "POD_SMOKE FAIL: $*" >&2
  exit 1
}
warn() {
  echo "POD_SMOKE WARN: $*" >&2
}
need() {
  command -v "$1" >/dev/null 2>&1 || fail "missing executable: $1"
}
have() {
  command -v "$1" >/dev/null 2>&1
}

echo "== static tools (dsh-tools-bin /opt/dsh-tools) =="
for t in gh kubectl flux talosctl hcloud aliyun tailscale tailscaled tssh; do
  need "$t"
done
echo "PATH=$PATH"
gh --version
kubectl version --client
flux --version
talosctl version --client
tailscale version
printf 'y\n' | hcloud version >/dev/null
aliyun --version
tssh --help >/dev/null

echo "== runtime tools =="
for t in dsh node pnpm git curl jq rg python3 pip3 bwrap wrangler agent-browser oci markitdown soffice pdftoppm libreoffice msmtp sshpass send-mail fetch-mail unzip xz rsync sqlite3; do
  need "$t"
done
dsh --version
python3 -c "import pptx, docx, openpyxl, pypdf, pandas; print('python-office-ok')"
node -e "require('pptxgenjs'); console.log('pptxgenjs-ok')"
HOME=/tmp soffice --version >/dev/null 2>&1 || fail "soffice --version"
pdftoppm -v >/dev/null 2>&1 || fail "pdftoppm -v"
send-mail --help >/dev/null
fetch-mail --help >/dev/null
msmtp --version >/dev/null
sshpass -V >/dev/null

echo "== bwrap (critical) =="
bwrap --ro-bind / / -- /bin/true || fail "bwrap cannot create a sandbox in this pod"

echo "== optional credentials =="
if [ -n "${GH_TOKEN:-}" ]; then
  GH_CONFIG_DIR="${GH_CONFIG_DIR:-/tmp/gh}" gh auth status || warn "GH_TOKEN present but gh auth status failed"
else
  warn "GH_TOKEN not set; gh API calls will fail"
fi
if [ -n "${DEEPSEEK_API_KEY:-}" ]; then
  echo "DEEPSEEK_API_KEY present (web_search provider should be ready)"
else
  warn "DEEPSEEK_API_KEY not set; web_search will be withheld"
fi
if [ -n "${SMTP_HOST:-}" ] && [ -n "${SMTP_USER:-}" ] && [ -n "${SMTP_PASS:-}" ] && [ -n "${SMTP_FROM:-}" ]; then
  echo "SMTP config present"
else
  warn "SMTP config incomplete; send-mail will fail"
fi
if [ -n "${BROWSER_CDP_URL:-}" ]; then
  echo "BROWSER_CDP_URL=$BROWSER_CDP_URL"
  H="${BROWSER_CDP_URL%/chromium}/json/version"
  case "$H" in
    ws://*) H="http://${H#ws://}" ;;
    wss://*) H="https://${H#wss://}" ;;
  esac
  curl -fsS -m 5 "$H" >/dev/null 2>&1 || warn "browserless CDP endpoint not reachable"
else
  warn "BROWSER_CDP_URL not set; agent-browser will not connect"
fi
for k in KUBECONFIG TALOSCONFIG TSSH_KEY; do
  if [ -n "$(printenv "$k" 2>/dev/null || true)" ]; then
    echo "$k set"
  else
    warn "$k not set"
  fi
done

echo "== egress =="
for u in https://github.com https://registry.npmjs.org https://api.deepseek.com; do
  code="$(curl -sS -m 8 -o /dev/null -w '%{http_code}' "$u" 2>/dev/null || true)"
  case "$code" in
    000|"") warn "cannot reach $u" ;;
    *) echo "OK $u (HTTP $code)" ;;
  esac
done

echo "POD_SMOKE_DONE"
