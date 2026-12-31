# dsh-tools-bin

DSH 的静态 CLI 工具层，和 `opencode-tools-bin` 同一套交付方式：

- 产物只有 `/tools/*`
- `deploy/deployment.yaml` 的 initContainer 把 `/tools` 拷进 emptyDir
- 主容器把 `/opt/dsh-tools` 前置到 `PATH`
- 工具升版只重建本镜像；dsh 升版不重建工具

## 工具

| 工具 | 版本 ARG | 用途 |
|---|---|---|
| gh | `GH_VERSION` | GitHub PR/API/run |
| kubectl | `KUBECTL_VERSION` | 集群操作 |
| flux | `FLUX_VERSION` | Flux 对账 |
| talosctl | `TALOSCTL_VERSION` | Talos 运维 |
| hcloud | `HCLOUD_VERSION` + sha256 | 华为云 KooCLI |
| aliyun | `ALIYUN_VERSION` | 阿里云 CLI |
| tailscale / tailscaled | `TAILSCALE_VERSION` | tailnet |

`tssh` 依赖 ssh，放主镜像 `/usr/local/bin`，不在本层。`oci`/`wrangler`/`agent-browser`/`markitdown`/Office 等运行时工具也在主镜像。

## 构建

```bash
docker build -f tools/Dockerfile -t dsh-tools-bin:dev .
docker run --rm --entrypoint sh dsh-tools-bin:dev -c '
  /tools/gh --version
  /tools/kubectl version --client
  /tools/flux --version
  /tools/talosctl version --client
  printf "y\n" | /tools/hcloud version
  /tools/aliyun --version
  /tools/tailscale version
'
```

CI 用 `.github/workflows/build-tools.yml`，推送 `link-seek/dsh-tools-bin:<tag>` + `:latest`，digest 写进 run summary。
