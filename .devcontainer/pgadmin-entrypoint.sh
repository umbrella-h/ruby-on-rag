#!/bin/sh
set -e

# Create servers.json with environment variables
mkdir -p /var/lib/pgadmin
cat > /var/lib/pgadmin/servers.json << JSONEOF
{
  "Servers": {
    "1": {
      "Name": "${POSTGRES_SERVER_NAME}",
      "Group": "Servers",
      "Host": "postgres",
      "Port": 5432,
      "MaintenanceDB": "postgres",
      "Username": "${POSTGRES_USER}",
      "SSLMode": "prefer",
      "PassFile": "/tmp/pgpass",
      "Shared": false
    }
  }
}
JSONEOF

# Create pgpass file with environment variables
mkdir -p /tmp
cat > /tmp/pgpass << PASSEOF
postgres:5432:*:${POSTGRES_USER}:${POSTGRES_PASSWORD}
PASSEOF

# Set strict permissions for password file (required by PostgreSQL)
chmod 600 /tmp/pgpass

# Ensure correct permissions for pgAdmin files
chmod 600 /var/lib/pgadmin/servers.json  # More restrictive: only owner can read/write

# Execute the original entrypoint
exec /entrypoint.sh "$@"
