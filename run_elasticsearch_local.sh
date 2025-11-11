#!/usr/bin/env bash
set -a
. .env
set +a


SLURM_JOB_ID="0"
# Container name with job ID to make it unique
CONTAINER_NAME_UNIQUE="${CONTAINER_NAME}-${SLURM_JOB_ID}"

VOLUME_DIR="${HOME}/tmp/volumes"
mkdir -p ${VOLUME_DIR}

# Pull Elasticsearch image if not exists
echo "Checking Elasticsearch image..."
if ! udocker images | grep -q "elasticsearch:${ELASTIC_VERSION}"; then
    echo "Pulling elasticsearch:${ELASTIC_VERSION}..."
    udocker pull elasticsearch:${ELASTIC_VERSION}
fi

# Create container
echo "Creating container ${CONTAINER_NAME_UNIQUE}..."
udocker create --name=${CONTAINER_NAME_UNIQUE} elasticsearch:${ELASTIC_VERSION}

# Setup execution mode (Pn mode is more compatible)
# https://indigo-dc.github.io/udocker/user_manual.html#3.27.%20setup:~:text=accelerated%20mode%20using%20seccomp
udocker setup --execmode=P1 ${CONTAINER_NAME_UNIQUE}

# Create data directory
DATA_DIR="${VOLUME_DIR}/elasticsearch_${SLURM_JOB_ID}"
mkdir -p ${DATA_DIR}

# Can use --publish-all map all container ports to random different ones (Not recommended)
# Run Elasticsearch container
echo "Starting Elasticsearch..."
udocker run \
  --user=$(id -u):$(id -g) \
  --env="discovery.type=single-node" \
  --env="ES_JAVA_OPTS=-Xms2g -Xmx2g" \
  --env="ELASTIC_PASSWORD=${ELASTIC_PASSWORD}" \
  --env="xpack.security.enabled=${ELASTIC_SECURITY}" \
  --env="cluster.routing.allocation.disk.threshold_enabled=false" \
  --env="bootstrap.memory_lock=false" \
  --volume=${DATA_DIR}:/usr/share/elasticsearch/data \
  --publish=${ELASTIC_PORT}:9200 \
  ${CONTAINER_NAME_UNIQUE} &

ES_PID=$!

# Wait for Elasticsearch to start
echo "Waiting for Elasticsearch to start..."
sleep 30

# Get the actual hostname/IP
HOSTNAME=$(hostname -f)
if [ -z "$HOSTNAME" ]; then
    HOSTNAME=$(hostname)
fi

# Check if Elasticsearch is running
MAX_RETRIES=3
RETRY_COUNT=0
while [ $RETRY_COUNT -lt $MAX_RETRIES ]; do
    if curl -s http://localhost:${ELASTIC_PORT} > /dev/null 2>&1; then
        echo "========================================"
        echo "✓ Elasticsearch is running!"
        echo "========================================"
        echo "Access Information:"
        echo "  Hostname: ${HOSTNAME}"
        echo "  Port: ${ELASTIC_PORT}"
        echo "  URL: http://${HOSTNAME}:${ELASTIC_PORT}"
        if [ "${ELASTIC_SECURITY}" = "true" ]; then
            echo "  Username: elastic"
            echo "  Password: ${ELASTIC_PASSWORD}"
        fi
        echo "========================================"
        echo ""
        echo "To connect from your local machine, use SSH port forwarding:"
        echo "  ssh -L ${ELASTIC_PORT}:${HOSTNAME}:${ELASTIC_PORT} <your_username>@<cluster_login_node>"
        echo ""
        echo "Then access: http://localhost:${ELASTIC_PORT}"
        echo "========================================"
        break
    fi
    echo "Waiting for Elasticsearch... (attempt $((RETRY_COUNT+1))/$MAX_RETRIES)"
    sleep 10
    RETRY_COUNT=$((RETRY_COUNT+1))
done

if [ $RETRY_COUNT -eq $MAX_RETRIES ]; then
    echo "ERROR: Elasticsearch failed to start within the timeout period"
    udocker logs ${CONTAINER_NAME_UNIQUE}
    exit 1
fi