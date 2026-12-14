#!/bin/bash
#
# Runs both MapRoulette backends in this container:
#   - the Scala (Play) API on port 9000, serving /api/v2/
#   - the Rust API (api-v3) on port 9001, serving /api/v3/
# If either process exits the other is stopped and the container exits, so docker's restart policy
# restarts the pair together.

set -eu

# Export every variable in api-v3.env. APPLICATION_SECRET is also read by Play (play.http.secret.key),
# so both backends sign and verify session cookies with the same key.
set -a
# shellcheck source=/dev/null
. /MapRouletteAPI/conf/api-v3.env
set +a
export LISTEN_ADDR="${LISTEN_ADDR:-0.0.0.0:9001}"

pids=()
stop_all() {
    trap - TERM INT
    for pid in "${pids[@]}"; do
        kill -TERM "$pid" 2>/dev/null || true
    done
    wait || true
}
trap 'stop_all; exit 143' TERM
trap 'stop_all; exit 130' INT

# The java process creates RUNNING_PID and it must not exist before attempting to start java.
# Delete the file just in case the process died and is restarting.
rm -f RUNNING_PID

/MapRouletteAPI/bin/maprouletteapi \
	-Dhttp.port=9000 \
	-Dconfig.resource=application-overrides.conf &
pids+=($!)
echo "Started the Scala API (pid $!) on port 9000"

/usr/local/bin/maproulette-api-v3 &
pids+=($!)
echo "Started the Rust api-v3 (pid $!) on $LISTEN_ADDR"

# Wait for whichever process exits first, then take the other one down with it.
status=0
wait -n "${pids[@]}" || status=$?
echo "A backend process exited with status $status; stopping the container" >&2
stop_all
exit "$status"
