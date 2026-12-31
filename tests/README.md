# 测试范围（与 opencode-tools 的差距）

| 层 | opencode-tools | 本仓 |
|---|---|---|
| 镜像构建期 | `goss-bake.yaml` + `dgoss` | `tests/runtime-smoke.sh`（shell 断言，build.yml 里 docker run） |
| 产品细测 | `fine-test.sh` + `e2e-cases/`（k3d + Flux + kubectl exec） | 未移植；`tests/pod-smoke.sh` 在真实 Pod 里做工具/凭据/egress 检查 |
| 配置冒烟 | `opencode debug config` | `dsh web --dump-config`（build.yml） |
| 静态 CLI | `opencode-tools-bin/fine-test.sh` | `build-tools.yml` 里对 `/tools` 逐个 `--version` / `--help` |

目前不是和 opencode 完全一样：**没有 goss/fine-test/e2e 选单**，因此“容器 → 宿主 SSH”这类真实链路没有自动覆盖。`tests/pod-smoke.sh` 已经覆盖最关键的生产前提：

- 静态 CLI 是否在 PATH
- `gh`/Python Office 库/`pptxgenjs`/LibreOffice/Poppler
- `bwrap --ro-bind / / -- /bin/true` 是否真的能建沙箱
- `GH_TOKEN`/`DEEPSEEK_API_KEY`/SMTP/`BROWSER_CDP_URL`/kubeconfig/talosconfig 是否就位
- GitHub/npm/DeepSeek egress

如果不满足，先在 DSH UI Bash 里跑：

```bash
sh tests/pod-smoke.sh
```

硬失败会 exit 1；凭据/egress 缺失只打 WARN。
