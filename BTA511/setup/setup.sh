#!/bin/bash
set -euxo pipefail # Exit if command exits with non-zero status

# --- 0. SECURITY CHECK ---
if [ -z "$PG_PASSWORD" ]; then
    echo "ERROR: PG_PASSWORD environment variable is not set."
    echo "Please run the script like this:"
    echo "PG_PASSWORD=\"your_secure_password\" ./setup.sh"
    exit 1
fi

# --- Configuration ---
STACK_NAME="511-stack"
DB_SERVICE="${STACK_NAME}_db"
DB_USER="postgres"
DB_NAME_1="northwind"
DB_NAME_2="pagila"
SECRET_NAME="511-db-password-secret"

# --- Dataset Paths ---
DATASET_1='northwind.tar'
DATASET_2='pagila.tar'

# --- 1. Cleanup and Secrets ---
# Remove stack, ignore error if non-existent
echo "--- 1. Cleaning up previous deployment ---"
docker stack rm "$STACK_NAME" || true

# Wait a moment
sleep 5

# Create secret if it doesn't exist
if ! docker secret inspect "$SECRET_NAME" &>/dev/null; then
    echo "Creating secret: $SECRET_NAME"
echo "$PG_PASSWORD" | docker secret create "$SECRET_NAME" -
fi

# --- 2. Deploy the stack ---

echo "--- 2. Deploy the stack ---"
docker stack deploy -c docker-compose.yml "$STACK_NAME"

# --- 3. Wait for Database Startup ---
echo "--- 3. Wait for PostgreSQL to initialize ---"
MAX_TRIES=60

for i in $(seq 1 $MAX_TRIES); do
    # Check service logs

if docker service logs "$DB_SERVICE" 2>&1 | grep -q "database system is ready to accept connections"; then
        echo "PostgreSQL is ready."
        break
    fi
    if [ $i -eq $MAX_TRIES ]; then
        echo "Database failed to start after 60 seconds. Exiting."
        exit 1
    fi
    sleep 2
done

# --- 4. Load Datasets ---

echo "--- 4. Loading datasets into $DB_NAME database ---"

# Find the Container ID of the running database service
DB_CONTAINER_ID=$(docker ps -q --filter "name=${DB_SERVICE}")

# Load Dataset 1: Northwinds
echo "-> Loading $DATASET_1..."
# Pipe the credentials securely using the PGPASSWORD environment variable inside the container command
PGPASSWORD="$PG_PASSWORD" docker exec -i "$DB_CONTAINER_ID" pg_restore \
    -U "$DB_USER" -d "$DB_NAME" -h localhost -v < "$DATASET_1"

# Load Dataset 2: Pagila
echo "-> Loading $DATASET_2..."
PGPASSWORD="$PG_PASSWORD" docker exec -i "$DB_CONTAINER_ID" pg_restore \
    -U "$DB_USER" -d "$DB_NAME" -h localhost -v < "$DATASET_2"

echo "--- Setup complete! ---"
echo "You can now connect PgAdmin to localhost:5432 using user '$DB_USER' and your password."