#!/usr/bin/env bash
# Entrypoint for the spiffe-agent image. Renders the agent config from
# environment variables and runs spire-agent. No config file or deploy script is
# needed; the image is self-contained and driven entirely by env.
#
# Required:
#   SPIRE_SERVER_ADDRESS  host or IP of the spire-server
#   SPIFFE_TRUST_DOMAIN   trust domain, must match the server
#   JOIN_TOKEN            one-time join token from the server
# Optional:
#   SPIRE_SERVER_PORT         default 8081
#   SPIRE_TRUST_BUNDLE_PATH   path to PEM/SPIFFE trust bundle for server verification (recommended)
#   SPIRE_INSECURE_BOOTSTRAP  set to "true" only for local dev when no trust bundle is mounted
set -euo pipefail

: "${SPIRE_SERVER_ADDRESS:?SPIRE_SERVER_ADDRESS is required}"
: "${SPIFFE_TRUST_DOMAIN:?SPIFFE_TRUST_DOMAIN is required}"
: "${JOIN_TOKEN:?JOIN_TOKEN is required}"
PORT="${SPIRE_SERVER_PORT:-8081}"
TRUST_BUNDLE_PATH="${SPIRE_TRUST_BUNDLE_PATH:-}"
INSECURE_BOOTSTRAP="${SPIRE_INSECURE_BOOTSTRAP:-false}"

if [ -n "$TRUST_BUNDLE_PATH" ]; then
    TRUST_CONFIG="    trust_bundle_path = \"${TRUST_BUNDLE_PATH}\""
elif [ "$INSECURE_BOOTSTRAP" = "true" ]; then
    echo "[agent] WARNING: SPIRE_INSECURE_BOOTSTRAP=true enabled; use SPIRE_TRUST_BUNDLE_PATH in production" >&2
    TRUST_CONFIG="    insecure_bootstrap = true"
else
    echo "ERROR: Set SPIRE_TRUST_BUNDLE_PATH to verify the SPIRE server trust bundle (or SPIRE_INSECURE_BOOTSTRAP=true for local dev only)." >&2
    exit 1
fi

cat > /tmp/spire-agent-rendered.conf <<EOF
agent {
    data_dir          = "/opt/spire/.data/agent"
    log_level         = "INFO"
    server_address    = "${SPIRE_SERVER_ADDRESS}"
    server_port       = "${PORT}"
    socket_path       = "/tmp/spire-agent/public/api.sock"
    trust_domain      = "${SPIFFE_TRUST_DOMAIN}"
${TRUST_CONFIG}
}

plugins {
    NodeAttestor "join_token" {
        plugin_data {}
    }

    KeyManager "disk" {
        plugin_data {
            directory = "/opt/spire/.data/agent/keys"
        }
    }

    WorkloadAttestor "unix" {
        plugin_data {}
    }
}
EOF

exec spire-agent run -config /tmp/spire-agent-rendered.conf -joinToken "$JOIN_TOKEN"
