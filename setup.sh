#!/bin/bash

set -e

# Load environment variables
if [ ! -f .env ]; then
    echo "Error: .env file not found. Copy .env.example to .env and configure it."
    exit 1
fi

source .env

# Determine primary and backup based on ACTIVE_POOL
if [ "$ACTIVE_POOL" = "blue" ]; then
    PRIMARY_HOST="blue_app"
    PRIMARY_PORT="${PORT:-3000}"
    BACKUP_HOST="green_app"
    BACKUP_PORT="${PORT:-3000}"
elif [ "$ACTIVE_POOL" = "green" ]; then
    PRIMARY_HOST="green_app"
    PRIMARY_PORT="${PORT:-3000}"
    BACKUP_HOST="blue_app"
    BACKUP_PORT="${PORT:-3000}"
else
    echo "Error: ACTIVE_POOL must be either 'blue' or 'green'"
    exit 1
fi

echo "Configuring nginx with:"
echo "  Active Pool: $ACTIVE_POOL"
echo "  Primary: $PRIMARY_HOST:$PRIMARY_PORT"
echo "  Backup: $BACKUP_HOST:$BACKUP_PORT"

# Generate nginx config from template
export PRIMARY_HOST PRIMARY_PORT BACKUP_HOST BACKUP_PORT ACTIVE_POOL
envsubst '${PRIMARY_HOST} ${PRIMARY_PORT} ${BACKUP_HOST} ${BACKUP_PORT} ${ACTIVE_POOL}' \
    < nginx.conf.template > nginx.conf

echo "Nginx configuration generated successfully."
