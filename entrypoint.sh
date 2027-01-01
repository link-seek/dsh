#!/bin/sh
set -eu

export DSH_HOME="${DSH_HOME:-/data/dsh}"
export DSH_TELEMETRY_MODE="${DSH_TELEMETRY_MODE:-DISABLED}"
export HOME="${HOME:-/root}"

mkdir -p "$DSH_HOME" /workspace
# 部署侧管理的 home-level patch（provider + 默认模型）；每次启动刷新，避免 PVC 旧配置漂移。
cp /etc/dsh/cordis.patch.yml "$DSH_HOME/cordis.patch.yml"

# GitHub SSH（deploy key 私钥由 Secret dsh-github-ssh 挂到 /etc/dsh-ssh/id_ed25519）。
# DSH Bash 沙箱会遮住 /root，SSH config / known_hosts / git 配置全部走 /etc。
if [ -f /etc/dsh-ssh/id_ed25519 ]; then
  chmod 600 /etc/dsh-ssh/id_ed25519 2>/dev/null || true
fi
git config --system user.name "DSH Agent"
git config --system user.email "dsh-agent@users.noreply.github.com"
git config --system init.defaultBranch main
git config --system core.sshCommand "ssh -F /etc/dsh/ssh_config -o IdentitiesOnly=yes"

if [ ! -d /workspace/.git ]; then
  git init -b main /workspace >/dev/null 2>&1 || true
  git -C /workspace config user.name dsh >/dev/null 2>&1 || true
  git -C /workspace config user.email dsh@local >/dev/null 2>&1 || true
  git -C /workspace commit --allow-empty -m init >/dev/null 2>&1 || true
fi

# 记忆插件：把镜像里的 bundle 同步到 $DSH_HOME/node_modules，home-level patch 里的
# `cognee-memory` 行才能被解析。每次启动覆盖（镜像即版本源），缺文件时静默降级。
if [ -d /opt/dsh-cognee ]; then
  mkdir -p "$DSH_HOME/node_modules/@linkseek"
  rm -rf "$DSH_HOME/node_modules/@linkseek/dsh-cognee-memory"
  cp -a /opt/dsh-cognee "$DSH_HOME/node_modules/@linkseek/dsh-cognee-memory"
  echo "dsh entrypoint: cognee bundle staged at \$DSH_HOME/node_modules/@linkseek/dsh-cognee-memory"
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
