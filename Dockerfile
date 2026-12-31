# dsh 试用镜像：ubuntu 24.04 + Node 24 + @deepseek-ai/dsh。
# 版本 pin：DSH_VERSION 单源头；本文件改动走 build.yml 构建推 SWR，digest 回写 deploy/deployment.yaml。
FROM ubuntu:24.04@sha256:261d8cb462e9e7dba34577fd5e443220b1d9cc650157958bbab4523a5c5124e2

ARG DSH_VERSION=0.4.0-rc.2
ARG PNPM_VERSION=12.31.0

USER root
SHELL ["/bin/bash", "-c"]
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl git python3 make g++ jq ripgrep bubblewrap openssh-client gnupg \
    && rm -rf /var/lib/apt/lists/* \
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

COPY config/cordis.patch.yml /etc/dsh/cordis.patch.yml
COPY config/ssh_config /etc/dsh/ssh_config
COPY config/known_hosts /etc/dsh/known_hosts
COPY entrypoint.sh /usr/local/bin/dsh-entrypoint
RUN chmod +x /usr/local/bin/dsh-entrypoint

WORKDIR /workspace
ENV DSH_HOME=/data/dsh
ENTRYPOINT ["/usr/local/bin/dsh-entrypoint"]
