#!/bin/sh
# Container entry point: run_gateway_instance.sh, with one addition.
#
#   entrypoint.sh [instance-name [gateway options...]]
#
# The gateway ends by itself with status 0 only when the commissioning-anonymous
# time limit is over, and it must then stay stopped. A restart policy would open
# a new unsecured session at once, so the container stays up, idle and unhealthy.
set -u

stopping=
/opt/fraktal-gateway/run_gateway_instance.sh "$@" &
child=$!
trap 'stopping=1; kill -TERM "$child" 2>/dev/null' TERM INT
wait "$child"
status=$?
if [ -n "$stopping" ]; then
  # The signal ended the first wait, not the gateway: let it close its session.
  wait "$child"
  exit $?
fi
if [ "$status" -ne 0 ]; then exit "$status"; fi

echo '[Fraktal/Gateway] stage=stopped detail=The gateway ended by itself and is not started again. Restart the container for a new session.'
sleep infinity &
child=$!
wait "$child"
exit 0
