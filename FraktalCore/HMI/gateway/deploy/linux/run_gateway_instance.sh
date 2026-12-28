#!/usr/bin/env sh
# systemd entry point for fraktal-gateway.service and fraktal-gateway@.service.
#
# systemd expands an unset ${VARIABLE} in ExecStart to nothing, so a flag whose
# variable was unset took the NEXT flag's name as its value. Each optional flag
# is emitted here only when its variable is set and non-empty.
#
#   run_gateway_instance.sh [instance-name [gateway options...]]
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
INSTANCE=${1:-}
if [ "$#" -gt 0 ]; then shift; fi

set -- \
  --plc-endpoint "${FRAKTAL_PLC_ENDPOINT:-opc.tcp://127.0.0.1:4840}" \
  --port "${FRAKTAL_GATEWAY_PORT:-8080}" \
  --web-root "$SCRIPT_DIR/web" \
  --security-profile "${FRAKTAL_GATEWAY_SECURITY_PROFILE:-production}" \
  "$@"
if [ -n "$INSTANCE" ]; then
  set -- --instance-name "$INSTANCE" "$@"
fi
if [ -n "${FRAKTAL_GATEWAY_APPLICATION_URI:-}" ]; then
  set -- "$@" --application-uri "$FRAKTAL_GATEWAY_APPLICATION_URI"
fi
if [ -n "${FRAKTAL_GATEWAY_CLIENT_CERTIFICATE:-}" ]; then
  set -- "$@" --client-certificate "$FRAKTAL_GATEWAY_CLIENT_CERTIFICATE"
fi
if [ -n "${FRAKTAL_GATEWAY_CLIENT_PRIVATE_KEY:-}" ]; then
  set -- "$@" --client-private-key "$FRAKTAL_GATEWAY_CLIENT_PRIVATE_KEY"
fi
if [ -n "${FRAKTAL_GATEWAY_TRUST_LIST:-}" ]; then
  set -- "$@" --trust-list "$FRAKTAL_GATEWAY_TRUST_LIST"
fi
if [ -n "${FRAKTAL_GATEWAY_CLUSTER_ADDRESS:-}" ]; then
  set -- "$@" --cluster-address "$FRAKTAL_GATEWAY_CLUSTER_ADDRESS" \
    --cluster-data "${STATE_DIRECTORY:?}/cluster-${INSTANCE:-default}"
fi

exec "$SCRIPT_DIR/fraktal_gateway" "$@"
