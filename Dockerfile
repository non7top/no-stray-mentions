ARG BASE=debian:trixie-slim
FROM ${BASE}

LABEL local.repo="non7top/no-stray-mentions" \
      local.purpose="test and lint runner for the shell scripts" \
      local.lifecycle="disposable"

RUN if command -v apt-get >/dev/null 2>&1; then \
        rm -rf /var/lib/apt/lists/* \
        && apt-get update \
        && apt-get install -y --no-install-recommends git shellcheck pre-commit \
        && rm -rf /var/lib/apt/lists/*; \
    else \
        apk add --no-cache git shellcheck; \
    fi

ENV HOME=/tmp
WORKDIR /src
