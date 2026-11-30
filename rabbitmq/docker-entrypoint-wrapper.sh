#!/bin/sh
# =============================================================================
# RabbitMQ entrypoint wrapper — reads Docker Secret file and exports the
# password as RABBITMQ_DEFAULT_PASS before handing off to the official
# RabbitMQ entrypoint.
#
# The official rabbitmq image does NOT support *_FILE env var conventions
# for RABBITMQ_DEFAULT_PASS, so we bridge the gap here.
# =============================================================================
set -e

SECRET_FILE="/run/secrets/rabbitmq_password"

if [ -f "$SECRET_FILE" ]; then
    # Read password from the Docker Secret file (strip trailing newline)
    RABBITMQ_DEFAULT_PASS="$(cat "$SECRET_FILE")"
    export RABBITMQ_DEFAULT_PASS
    echo "[entrypoint] RabbitMQ password loaded from Docker Secret."
else
    echo "[entrypoint] WARNING: Secret file '$SECRET_FILE' not found. Using default password."
fi

# Hand off to the official RabbitMQ entrypoint
exec docker-entrypoint.sh "$@"
