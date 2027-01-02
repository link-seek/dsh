# dsh 试用镜像：ubuntu 24.04 + Node 24 + @deepseek-ai/dsh。
# 版本 pin：DSH_VERSION 单源头；本文件改动走 build.yml 构建推 SWR，digest 回写 deploy/deployment.yaml。
FROM ubuntu:24.04@sha256:261d8cb462e9e7dba34577fd5e443220b1d9cc650157958bbab4523a5c5124e2

ARG DSH_VERSION=0.4.0-rc.2
ARG PNPM_VERSION=12.31.0
# 运行时工具版本 pin：bump 只改这里，构建期冒烟会挡住装坏的情况。
ARG OCI_CLI_VERSION=3.99.1
ARG MARKITDOWN_VERSION=0.1.10
ARG PYTHON_PPTX_VERSION=1.0.2
ARG PYTHON_DOCX_VERSION=1.2.0
ARG OPENPYXL_VERSION=3.1.5
ARG PYPDF_VERSION=7.4.2
ARG MARKDOWN_VERSION=3.11.5
ARG PREMAILER_VERSION=3.10.0
ARG CERTIFI_VERSION=2026.11.20
ARG WRANGLER_VERSION=4.169.1
ARG AGENT_BROWSER_VERSION=0.45.0
ARG PPTXGENJS_VERSION=4.0.1
# 记忆插件：link-seek/opencode-cognee 的 tag（共享 core 的 DSH adapter）。
# 构建期取 tag 源码并转译成纯 JS（Node 拒绝在 node_modules 下剥 TS 类型）。
ARG OPENCODE_COGNEE_VERSION=0.6.4
ARG TYPESCRIPT_VERSION=5.9.3

USER root
SHELL ["/bin/bash", "-c"]
ENV DEBIAN_FRONTEND=noninteractive
# 时区/UTF-8/全局 Node 模块路径：沙箱内 node -e require('pptxgenjs') 依赖 NODE_PATH。
ENV TZ=Asia/Shanghai \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    NODE_PATH=/usr/lib/node_modules

# 基础运行时 + 日常工具：
# - python3-pip/venv：pip 装 oci/markitdown/Office 库，运行时也能建 venv
# - 只装 Writer/Impress/Calc 三个组件（不装 base/draw/math），控制镜像体积
# - fonts-wqy-zenhei 是 CJK 字体（比 fonts-noto-cjk 小很多），配合 LibreOffice 渲染中文
# - msmtp：send-mail；sshpass：密码主机；unzip/xz/rsync/sqlite3：日常文件操作
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl git python3 python3-pip python3-venv make g++ jq ripgrep bubblewrap openssh-client gnupg \
      msmtp sshpass libreoffice-core libreoffice-common libreoffice-writer libreoffice-impress libreoffice-calc \
      poppler-utils fonts-wqy-zenhei fontconfig unzip xz-utils rsync sqlite3 tzdata \
    && rm -rf /var/lib/apt/lists/* \
    && ln -snf "/usr/share/zoneinfo/${TZ}" /etc/localtime \
    && mkdir -p /etc/apt/keyrings \
    && curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg \
    && echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_24.x nodistro main" > /etc/apt/sources.list.d/nodesource.list \
    && apt-get update && apt-get install -y --no-install-recommends nodejs \
    && rm -rf /var/lib/apt/lists/* \
    && node --version

RUN npm install -g "@deepseek-ai/dsh@${DSH_VERSION}" "pnpm@${PNPM_VERSION}" \
    && npm cache clean --force \
    && rm -rf /root/.npm \
    && dsh --version \
    && pnpm --version

# Python 工具链：Office 库 + OCI CLI + markitdown + 邮件 markdown 依赖。
RUN pip3 install --no-cache-dir --break-system-packages \
      "certifi==${CERTIFI_VERSION}" \
      "oci-cli==${OCI_CLI_VERSION}" \
      "markitdown==${MARKITDOWN_VERSION}" \
      "python-pptx==${PYTHON_PPTX_VERSION}" \
      "python-docx==${PYTHON_DOCX_VERSION}" \
      "openpyxl==${OPENPYXL_VERSION}" \
      "pypdf==${PYPDF_VERSION}" \
      "markdown==${MARKDOWN_VERSION}" \
      "premailer==${PREMAILER_VERSION}" \
    && oci --version \
    && markitdown --version

# Node 工具链：wrangler、agent-browser、pptxgenjs（Anthropic pptx skill 用）。
RUN npm install -g "wrangler@${WRANGLER_VERSION}" "agent-browser@${AGENT_BROWSER_VERSION}" "pptxgenjs@${PPTXGENJS_VERSION}" \
    && npm cache clean --force \
    && rm -rf /root/.npm \
    && wrangler --version \
    && agent-browser --version \
    && node -e "require('pptxgenjs'); console.log('pptxgenjs-ok')"

# 邮件/SSH 包装：配置全走环境变量，脚本与 opencode-tools 同源。
COPY scripts/send-mail.sh /usr/local/bin/send-mail
COPY scripts/fetch-mail.py /usr/local/bin/fetch-mail
COPY scripts/md2html.py /usr/local/lib/send-mail/md2html.py
COPY scripts/tssh.sh /usr/local/bin/tssh
RUN chmod +x /usr/local/bin/send-mail /usr/local/bin/fetch-mail /usr/local/bin/tssh \
    && send-mail --help >/dev/null \
    && fetch-mail --help >/dev/null \
    && tssh --help >/dev/null

# 构建期冒烟：文档链、邮件、压缩/同步、SQLite、Office 库都要能实际加载。
RUN set -eux; \
    python3 -c "import pptx, docx, openpyxl, pypdf; print('python-office-ok')"; \
    soffice --version >/dev/null 2>&1; \
    pdftoppm -v >/dev/null 2>&1; \
    msmtp --version >/dev/null; \
    sshpass -V >/dev/null; \
    unzip -v >/dev/null; \
    xz --version >/dev/null; \
    rsync --version >/dev/null; \
    sqlite3 --version >/dev/null

# Cognee 记忆 bundle：共享 core 的 DSH adapter（adapters/dsh + .opencode/plugins/cognee）。
# 只装 tag 源码、不装 npm 包；转译脚本需要 typescript，用 --no-save 装到构建目录，构建后清掉。
RUN set -eux; \
    curl -fsSL -o /tmp/cognee.tgz \
      "https://github.com/link-seek/opencode-cognee/archive/refs/tags/v${OPENCODE_COGNEE_VERSION}.tar.gz"; \
    tar -xzf /tmp/cognee.tgz -C /tmp; \
    cd "/tmp/opencode-cognee-${OPENCODE_COGNEE_VERSION}"; \
    npm install --no-save --no-audit --no-fund "typescript@${TYPESCRIPT_VERSION}" >/dev/null; \
    node scripts/build-dsh-bundle.mjs; \
    mkdir -p /opt/dsh-cognee; \
    cp -a dist/dsh-plugin/. /opt/dsh-cognee/; \
    cd /; \
    node -e "import('/opt/dsh-cognee/adapters/dsh/index.js').then((m) => { if (typeof m.apply !== 'function') throw new Error('missing apply'); console.log('dsh-cognee-ok') })"; \
    test -f /opt/dsh-cognee/cordis.patch.yml; \
    ! find /opt/dsh-cognee -name '*.ts' | grep -q .; \
    rm -rf /tmp/cognee.tgz "/tmp/opencode-cognee-${OPENCODE_COGNEE_VERSION}" /opt/dsh-cognee/node_modules

COPY config/cordis.patch.yml /etc/dsh/cordis.patch.yml
COPY config/ssh_config /etc/dsh/ssh_config
COPY config/known_hosts /etc/dsh/known_hosts
COPY entrypoint.sh /usr/local/bin/dsh-entrypoint
RUN chmod +x /usr/local/bin/dsh-entrypoint \
    && grep -q 'cognee-memory' /etc/dsh/cordis.patch.yml

WORKDIR /workspace
ENV DSH_HOME=/data/dsh
ENTRYPOINT ["/usr/local/bin/dsh-entrypoint"]
