#!/bin/sh
# dsh 运行镜像的构建期冒烟：只验证“镜像里工具真的在、真的能跑”，
# 不依赖网络、SMTP、浏览器或 Kubernetes 凭据。
# build.yml 在 docker run 里执行；部署后的完整检查见 tests/pod-smoke.sh。
set -eu

fail() {
  echo "SMOKE FAIL: $*" >&2
  exit 1
}

need() {
  command -v "$1" >/dev/null 2>&1 || fail "missing executable: $1"
}

echo "== core =="
need dsh
need node
need npm
need pnpm
need git
need curl
need jq
need rg
need python3
need pip3
need bwrap

dsh --version
node --version
pnpm --version
git --version
curl --version | head -1
jq --version
rg --version | head -1
python3 --version
pip3 --version
bwrap --version

echo "== office =="
need soffice
need pdftoppm
need libreoffice
soffice --version >/dev/null 2>&1 || fail "soffice --version"
pdftoppm -v >/dev/null 2>&1 || fail "pdftoppm -v"
python3 -c "import pptx, docx, openpyxl, pypdf, pandas; print('python-office-ok')"

echo "== node tools =="
need wrangler
need agent-browser
need oci
need markitdown
wrangler --version
agent-browser --version
oci --version
markitdown --version
node -e "require('pptxgenjs'); console.log('pptxgenjs-ok')"

echo "== mail / ssh =="
need msmtp
need sshpass
need send-mail
need fetch-mail
need tssh
send-mail --help >/dev/null
fetch-mail --help >/dev/null
tssh --help >/dev/null
msmtp --version >/dev/null
sshpass -V >/dev/null

echo "== archives / fs =="
need unzip
need xz
need rsync
need sqlite3
unzip -v >/dev/null
xz --version >/dev/null
rsync --version >/dev/null
sqlite3 --version >/dev/null

echo "== python venv =="
rm -rf /tmp/dsh-smoke-venv
python3 -m venv /tmp/dsh-smoke-venv
/tmp/dsh-smoke-venv/bin/python --version >/dev/null
rm -rf /tmp/dsh-smoke-venv

echo "RUNTIME_SMOKE_OK"
