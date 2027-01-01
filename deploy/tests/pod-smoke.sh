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

echo "== core tools =="
for t in dsh node npm pnpm git curl jq rg python3 pip3 bwrap; do
  need "$t"
done
dsh --version
node --version
npm --version >/dev/null
pnpm --version
git --version
curl --version | head -1
jq --version
echo '{"ok":true}' | jq -e '.ok'
rg --version | head -1
python3 --version
pip3 --version >/dev/null
bwrap --version

echo "== runtime tools =="
for t in wrangler agent-browser oci markitdown soffice pdftoppm libreoffice msmtp sshpass send-mail fetch-mail unzip xz rsync sqlite3; do
  need "$t"
done
python3 -c "import pptx, docx, openpyxl, pypdf; print('python-office-ok')"
node -e "require('pptxgenjs'); console.log('pptxgenjs-ok')"
wrangler --version
agent-browser --version
oci --version
markitdown --version
HOME=/tmp soffice --version >/dev/null 2>&1 || fail "soffice --version"
pdftoppm -v >/dev/null 2>&1 || fail "pdftoppm -v"
send-mail --help >/dev/null
fetch-mail --help >/dev/null
msmtp --version >/dev/null
sshpass -V >/dev/null

echo "== mail behavior =="
tmp_mail="$(mktemp)"
if env -u SMTP_HOST -u SMTP_PORT -u SMTP_USER -u SMTP_PASS -u SMTP_FROM -u MAIL_DEFAULT_TO \
  send-mail no-one@example.com subj body >"$tmp_mail" 2>&1; then
  fail "send-mail missing config unexpectedly succeeded"
else
  [ "$?" -eq 2 ] || { cat "$tmp_mail" >&2; rm -f "$tmp_mail"; fail "send-mail missing config exit != 2"; }
  grep -q "缺少邮件配置" "$tmp_mail" || { cat "$tmp_mail" >&2; rm -f "$tmp_mail"; fail "send-mail missing config message"; }
fi
rm -f "$tmp_mail"

tmp_mail="$(mktemp)"
if env -u IMAP_HOST -u IMAP_PORT -u IMAP_USER -u IMAP_PASS -u SMTP_USER -u SMTP_PASS \
  fetch-mail list >"$tmp_mail" 2>&1; then
  fail "fetch-mail missing config unexpectedly succeeded"
else
  [ "$?" -eq 2 ] || { cat "$tmp_mail" >&2; rm -f "$tmp_mail"; fail "fetch-mail missing config exit != 2"; }
  grep -q "缺少邮件配置" "$tmp_mail" || { cat "$tmp_mail" >&2; rm -f "$tmp_mail"; fail "fetch-mail missing config message"; }
fi
rm -f "$tmp_mail"

printf '# T\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\n> q\n' >/tmp/dsh-smoke.md
python3 /usr/local/lib/send-mail/md2html.py /tmp/dsh-smoke.md /tmp/dsh-smoke.html
grep -q 'style="' /tmp/dsh-smoke.html || fail "md2html did not inline styles"
rm -f /tmp/dsh-smoke.md /tmp/dsh-smoke.html

echo "== ssh wrapper =="
if [ -n "${TSSH_KEY:-}" ] && [ -r "$TSSH_KEY" ]; then
  tssh --dry-run example.invalid -- true 2>/tmp/dsh-tssh.txt | grep -q 'BatchMode=yes' || {
    cat /tmp/dsh-tssh.txt >&2; rm -f /tmp/dsh-tssh.txt; fail "tssh dry-run missing BatchMode"; }
  tssh --dry-run example.invalid -- true 2>/dev/null | grep -q 'StrictHostKeyChecking=accept-new' || fail "tssh dry-run missing StrictHostKeyChecking"
  rm -f /tmp/dsh-tssh.txt
  echo "tssh dry-run OK"
else
  warn "TSSH_KEY missing/unreadable; tssh dry-run skipped"
fi

echo "== bwrap =="
if bwrap --ro-bind / / -- /bin/true; then
  echo "bwrap OK"
elif [ "${DSH_PERMISSION_MODE:-}" = "danger-full-access" ]; then
  warn "bwrap unavailable; DSH is configured as danger-full-access (no process sandbox)"
else
  fail "bwrap cannot create a sandbox in this pod"
fi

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
for k in KUBECONFIG TALOSCONFIG; do
  path="$(printenv "$k" 2>/dev/null || true)"
  if [ -n "$path" ] && [ -s "$path" ]; then
    echo "$k file ok ($path)"
  else
    warn "$k missing or empty (Infisical KUBECONFIG/TALOSCONFIG not synced yet?)"
  fi
done
if [ -n "${KUBECONFIG:-}" ] && [ -s "${KUBECONFIG:-}" ]; then
  if kubectl --kubeconfig "$KUBECONFIG" get nodes --request-timeout=8s >/tmp/dsh-nodes.txt 2>&1; then
    echo "kubectl cluster OK ($(grep -c ' Ready ' /tmp/dsh-nodes.txt) nodes)"
  else
    warn "kubectl cluster probe failed: $(tail -1 /tmp/dsh-nodes.txt)"
  fi
  rm -f /tmp/dsh-nodes.txt
fi
if [ -n "${TALOSCONFIG:-}" ] && [ -s "${TALOSCONFIG:-}" ]; then
  talosctl --talosconfig "$TALOSCONFIG" config info 2>/tmp/dsh-talos.txt | sed 's/^/talos: /' || warn "talosctl config info failed: $(tail -1 /tmp/dsh-talos.txt)"
  rm -f /tmp/dsh-talos.txt
fi

echo "== cognee memory bundle =="
# 记忆插件烘在 /opt/dsh-cognee（link-seek/opencode-cognee 的 DSH adapter，构建期转译成纯 JS）。
# 缺包/有残留 .ts 都算硬失败：那说明镜像构建期的检查被绕过了。
if [ -d /opt/dsh-cognee ]; then
  [ -f /opt/dsh-cognee/adapters/dsh/index.js ] || fail "cognee bundle missing adapters/dsh/index.js"
  [ -f /opt/dsh-cognee/cordis.patch.yml ] || fail "cognee bundle missing cordis.patch.yml"
  find /opt/dsh-cognee -name '*.ts' | grep -q . && fail "cognee bundle still contains .ts sources"
  node -e "import('/opt/dsh-cognee/adapters/dsh/index.js').then((m) => { if (typeof m.apply !== 'function') throw new Error('missing apply'); console.log('cognee-bundle-ok') })" \
    || fail "cognee bundle cannot be imported"
  grep -q 'cognee-memory' /etc/dsh/cordis.patch.yml || fail "home patch missing the cognee-memory row"
else
  fail "cognee bundle directory /opt/dsh-cognee missing"
fi
if [ -n "${COGNEE_DSH_IDENTITY:-}" ] && [ -n "${COGNEE_BROKER_TOKEN:-}" ]; then
  echo "OK cognee credentials present (identity=${COGNEE_DSH_IDENTITY})"
else
  warn "COGNEE_DSH_IDENTITY/COGNEE_BROKER_TOKEN not set; memory stays disabled"
fi

echo "== egress =="
for u in https://github.com https://registry.npmjs.org https://api.deepseek.com; do
  code="$(curl -sS -m 8 -o /dev/null -w '%{http_code}' "$u" 2>/dev/null || true)"
  case "$code" in
    000|"") warn "cannot reach $u" ;;
    *) echo "OK $u (HTTP $code)" ;;
  esac
done

echo "POD_SMOKE_DONE"
