# link-seek/dsh

DeepSeek Harness (DSH) 试用实例：镜像构建 + Kubernetes 部署清单（catalog 模式）。

- 实例：`dsh-xieyucheng` namespace，1 副本，Longhorn RWX PVC（`dsh-work` / `dsh-data` 各 5Gi）
- 入口：`https://dsh.xieyucheng.top`（Traefik / ali-sz，HTTPS 终止在边缘，DSH 监听 Pod IP 的 3080）
- 模型：自定义 Provider 走自家脱敏网关
  - `corouter` → `opendesign-go-policy.gateway:14003/v1`（主模型 `deepseek-v4.1-flash-eco`）
  - `litellm` → `opencode-go-policy.gateway:14002/v1`
- Secret：`dsh-xieyucheng-env` 由 Infisical Operator 从 `platform-opencode-xieyucheng` 同步（只引用 key，值不进仓库）
- 认证：DSH 自带启动 URL token（每次重启变化，从 Pod 日志取）+ 签名会话 cookie；试用期不加额外入口认证
- 版本：DSH 仍是 developer preview，镜像按 `@deepseek-ai/dsh` 版本 + digest pin；升级 = 改 `Dockerfile` 的 `ARG DSH_VERSION` / 重新 build 后更新 `deploy/deployment.yaml` 的 digest

## 目录

```
Dockerfile                      # ubuntu 24.04 + Node 24 + @deepseek-ai/dsh
entrypoint.sh                   # 写 home patch + 启动 dsh web
config/cordis.patch.yml         # home-level provider 配置（烘进镜像，启动时同步到 $DSH_HOME）
deploy/                         # Kustomize 清单：namespace/PVC/Deployment/Service/IngressRoute/Infisical CR
.github/workflows/build.yml     # 构建并推 SWR，输出 digest
.github/workflows/publish.yml   # 把 deploy/ 推成 OCI manifests artifact（Flux catalog 拉取）
```

## 交付链

```
push main（镜像文件）→ build.yml → swr.../link-seek/dsh:<DSH_VERSION> + :latest + digest
push main（deploy/**）→ publish.yml → oci://swr.../link-seek/dsh-manifests:latest
k8s-platform/clusters/prod/catalog/dsh.yaml → Flux OCIRepository/Kustomization → 对账
```

## 取登录链接（token 每次重启变）

```bash
kubectl -n dsh-xieyucheng logs deploy/dsh | grep -E 'http://|https://|token='
```

打开带 `?token=...` 的链接后浏览器会换成会话 cookie（30 天有效）。首次进入需在 UI 里选择 workspace `/workspace`。
