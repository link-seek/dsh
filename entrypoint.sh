#!/bin/sh
set -eu

export DSH_HOME="${DSH_HOME:-/data/dsh}"
export DSH_TELEMETRY_MODE="${DSH_TELEMETRY_MODE:-DISABLED}"
export HOME="${HOME:-/root}"

mkdir -p "$DSH_HOME" /workspace
# 部署侧管理的 home-level patch（provider + 默认模型）；每次启动刷新，避免 PVC 旧配置漂移。
cp /etc/dsh/cordis.patch.yml "$DSH_HOME/cordis.patch.yml"

if [ ! -d /workspace/.git ]; then
  git init -b main /workspace >/dev/null 2>&1 || true
  git -C /workspace config user.name dsh >/dev/null 2>&1 || true
  git -C /workspace config user.email dsh@local >/dev/null 2>&1 || true
  git -C /workspace commit --allow-empty -m init >/dev/null 2>&1 || true
fi

# DSH 拒绝 --host 0.0.0.0，只能绑定具体地址；容器内绑定 Pod IP，外部由 Traefik 终止 TLS。
POD_IP="${POD_IP:-127.0.0.1}"
echo "dsh entrypoint: host=${POD_IP} DSH_HOME=${DSH_HOME} version=$(dsh --version 2>/dev/null || true)"
exec dsh web \
  --host "$POD_IP" \
  --port 3080 \
  --public-url "https://dsh.xieyucheng.top/" \
  --trusted-host dsh.xieyucheng.top \
  --no-open
