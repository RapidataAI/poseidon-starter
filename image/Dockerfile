# Minimal org vessel image: poseidon-core-os plus Claude Code (no public Poseidon image ships Claude Code).
# Add org toolchains under /usr/local/bin and executable boot hooks under image/init.d/.
ARG OS_IMAGE=ghcr.io/rapidataai/poseidon-core-os:v0.1.274
FROM ${OS_IMAGE}

USER root
# renovate: datasource=npm depName=@anthropic-ai/claude-code
ARG CLAUDE_CODE_VERSION=2.1.337
RUN BASE=https://downloads.claude.ai/claude-code-releases \
    && case "$(dpkg --print-architecture)" in \
         amd64) CPLAT="linux-x64" ;; \
         arm64) CPLAT="linux-arm64" ;; \
         *) echo "unsupported architecture for claude" >&2; exit 1 ;; \
       esac \
    && SUM="$(curl -fsSL "$BASE/$CLAUDE_CODE_VERSION/manifest.json" | jq -r ".platforms[\"$CPLAT\"].checksum")" \
    && curl -fsSL "$BASE/$CLAUDE_CODE_VERSION/$CPLAT/claude" -o /usr/local/bin/claude \
    && echo "$SUM  /usr/local/bin/claude" | sha256sum -c - \
    && chmod 0755 /usr/local/bin/claude \
    && HOME=/tmp/claude-home claude --version \
    && rm -rf /tmp/claude-home

# Install org compilers, SDKs, or CLIs under /usr/local/bin (never /opt/poseidon/bin, shadowed at runtime).
COPY init.d/ /opt/org/init.d/
RUN chmod 0755 /opt/org/init.d/*.sh 2>/dev/null || true

USER agent
