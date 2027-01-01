# link-seek/dsh

DeepSeek Harness (DSH) 试用实例：镜像构建 + Kubernetes 部署清单（catalog 模式）。

- 实例：`dsh-xieyucheng` namespace，1 副本，Longhorn RWX PVC（`dsh-work` / `dsh-data` 各 5Gi）
- 入口：`https://dsh.xieyucheng.top`（Traefik / ali-sz，HTTPS 终止在边缘，DSH 监听 Pod IP 的 3080）
- 模型：自定义 Provider 走自家脱敏网关
  - `corouter` → `opendesign-go-policy.gateway:14003/v1`（主模型 `deepseek-v4.1-flash-eco`）
  - `litellm` → `opencode-go-policy.gateway:14002/v1`
- Secret：`dsh-xieyucheng-env`（试用期由 `dsh-xieyucheng-agent` 从同源 env 值手工播种；本 ns 临时 Role/RoleBinding `dsh-trial-secret-writer` 只允许写 Secret）
  - 原计划 Infisical 同步：`deploy/infisical.yaml` 已备好，但 2026-12-30 Talos CA 轮换后 `infisical` 仓的 `TALOSCONFIG_B64` 未更新，`iac` workflow 卡在 talosctl kubeconfig；更新该仓 secret 后可切回并收回 RBAC
- 镜像仓库 `link-seek/dsh` 已设为公开（Pod 内无 `swr-pull`；manifests 仓库仍私有，Flux 用 `swr-creds`）
- 认证：DSH 自带启动 URL token（每次重启变化，从 Pod 日志取）+ 签名会话 cookie；试用期不加额外入口认证
- 版本：DSH 仍是 developer preview，镜像按 `@deepseek-ai/dsh` 版本 + digest pin；升级 = 改 `Dockerfile` 的 `ARG DSH_VERSION` / 重新 build 后更新 `deploy/deployment.yaml` 的 digest

## 目录

```
Dockerfile                      # ubuntu 24.04 + Node 24 + @deepseek-ai/dsh + 运行时工具
tools/Dockerfile                # dsh-tools-bin：gh/kubectl/flux/talosctl/hcloud/aliyun/tailscale/tssh
entrypoint.sh                   # 写 home patch + 启动 dsh web
config/cordis.patch.yml         # home-level provider 配置（烘进镜像，启动时同步到 $DSH_HOME）
scripts/                        # send-mail / fetch-mail / md2html / tssh（与 opencode-tools 同源）
tests/runtime-smoke.sh          # 构建期镜像冒烟（build.yml 里 docker run）
tests/pod-smoke.sh              # 部署后 Pod 冒烟（含 bwrap/egress/凭据检查）
deploy/                         # Kustomize 清单：namespace/PVC/Deployment/Service/IngressRoute/Infisical CR
.github/workflows/build.yml     # 构建并推 dsh 主镜像，输出 digest
.github/workflows/build-tools.yml # 构建并推 dsh-tools-bin，输出 digest
.github/workflows/publish.yml   # 把 deploy/ 推成 OCI manifests artifact（Flux catalog 拉取）
```

## 工具与变量（日常用）

静态 CLI 在 `dsh-tools-bin`，由 `deploy/deployment.yaml` 的 initContainer 拷到 `/opt/dsh-tools`；运行时工具（python-pptx、LibreOffice、wrangler、agent-browser、oci、markitdown、send-mail 等）在 dsh 主镜像。加静态工具只重建 tools 镜像；升级 dsh 只重建主镜像。

`dsh-xieyucheng-env` 里按需 seed（全部 optional，缺失时 Pod 仍能起，对应工具报错）：

```text
GH_TOKEN DEEPSEEK_API_KEY
SMTP_HOST SMTP_PORT SMTP_USER SMTP_PASS SMTP_FROM
IMAP_HOST IMAP_PORT IMAP_USER IMAP_PASS
CLOUDFLARE_API_TOKEN CF_AI_TOKEN
HCLOUD_AK HCLOUD_SK
ALIBABACLOUD_ACCESS_KEY_ID ALIBABACLOUD_ACCESS_KEY_SECRET
OCI_CLI_USER OCI_CLI_TENANCY OCI_CLI_FINGERPRINT OCI_CLI_KEY_CONTENT OCI_CLI_REGION
```

可选 Secret：`dsh-kubeconfig`（key `config`）、`dsh-talosconfig`（key `config`）、`dsh-ssh-keys`（私钥文件）。`BROWSER_CDP_URL` 默认指向 `browserless.opencode-xieyucheng.svc`。

构建期冒烟由 `tests/runtime-smoke.sh` 覆盖；部署后在 DSH UI Bash 里跑 `sh tests/pod-smoke.sh`（或拷到容器里跑），会检查静态 CLI、Office/Node 库、bwrap 和 egress。`bwrap` 失败说明 Pod 的用户命名空间被禁，不能只看工具装没装。

## 长期记忆（cognee-memory）

DSH 侧复用 `link-seek/opencode-cognee` 的共享 core，只加一个 adapter：

- 构建期按 `ARG OPENCODE_COGNEE_VERSION` 取该仓 tag 源码，`scripts/build-dsh-bundle.mjs` 转译成纯 JS（Node 拒绝在 `node_modules` 下剥 TS 类型），落到镜像 `/opt/dsh-cognee`；构建期 import 冒烟 + 断言 bundle 里没有残留 `.ts`。
- entrypoint 每次启动把 `/opt/dsh-cognee` 同步到 `$DSH_HOME/node_modules/@linkseek/dsh-cognee-memory`（PVC 侧，镜像即版本源）。
- `config/cordis.patch.yml` 里 `id: cognee-memory` 那行把它插进 Cordis 树；缺包或身份没配时插件 fail-closed，日志写 `memory disabled`，不影响 DSH 启动。
- 这个包同时声明了 `dsh.bundle`（npm 侧用 `dsh plugin add` 也能当 bundle 层装，见 adapter README）。

绑定变量（`dsh-xieyucheng-env` 里全部 optional）：

```text
COGNEE_DSH_IDENTITY=xieyucheng        # 一个实例服务一个人；空 = 记忆关闭
COGNEE_BASE_URL=http://cognee.cognee-trial.svc.cluster.local:8001
COGNEE_BROKER_URL=http://cognee-token-broker.cognee-trial.svc.cluster.local:8787
COGNEE_BROKER_TOKEN                   # 真值只在 Infisical / 集群 Secret
COGNEE_CAPTURE_MODE=add COGNEE_RECALL_EVERY_TURN=1
```

自检：`dsh --profile web --dump-config | grep cognee-memory` 应看到该行；真实跑一轮后
`memory_status` / `memory_search` 可用，`$DSH_HOME/.local/share/opencode/cognee/*.json` 的 outbox 会清空（`pending 0`）。

## 交付链

```
push main（Dockerfile/scripts/tests）→ build.yml → swr.../link-seek/dsh:<DSH_VERSION> + :latest + digest
push main（tools/**）→ build-tools.yml → swr.../link-seek/dsh-tools-bin:<tag> + :latest + digest
push main（deploy/**）→ publish.yml → oci://swr.../link-seek/dsh-manifests:latest
k8s-platform/clusters/prod/catalog/dsh.yaml → Flux OCIRepository/Kustomization → 对账
```

## 取登录链接（token 每次重启变）

```bash
kubectl -n dsh-xieyucheng logs deploy/dsh | grep -E 'http://|https://|token='
```

打开带 `?token=...` 的链接后浏览器会换成会话 cookie（30 天有效）。首次进入需在 UI 里选择 workspace `/workspace`。
