#!/bin/bash
#SBATCH --job-name=elasticsearch
#SBATCH --output=elasticsearch_%j.log
#SBATCH --error=elasticsearch_%j.err
#SBATCH --time=24:00:00
#SBATCH --mem=8G
#SBATCH --cpus-per-task=4
#SBATCH --nodes=1
#SBATCH --ntasks=1

# Load environment variables
set -a
source .env
set +a

# Print job information
echo "========================================"
echo "Job started at: $(date)"
echo "Job ID: $SLURM_JOB_ID"
echo "Running on node: $SLURMD_NODENAME"
echo "========================================"

# Save job ID for Makefile
echo "$SLURM_JOB_ID" > .job_id

VOLUME_DIR="${HOME}/tmp/volumes"
mkdir -p ${VOLUME_DIR}

# Setup udocker
export UDOCKER_DIR=${HOME}/.udocker
export PATH=${UDOCKER_DIR}/bin:${PATH}

# Initialize udocker if not exists
if [ ! -d "${UDOCKER_DIR}" ]; then
    echo "Installing udocker..."
    mkdir -p ${HOME}/tmp
    curl https://download.udocker.eu/udocker-1.3.10.tar.gz -o ${HOME}/tmp/udocker.tar.gz
    tar xzvf ${HOME}/tmp/udocker.tar.gz -C ${HOME}
    mkdir -p ${UDOCKER_DIR}/bin
    mv ${HOME}/udocker ${UDOCKER_DIR}/bin/
    chmod +x ${UDOCKER_DIR}/bin/udocker
    udocker install
fi

# Container name with job ID to make it unique
CONTAINER_NAME_UNIQUE="${CONTAINER_NAME}-${SLURM_JOB_ID}"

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

# Keep the job running
echo "Elasticsearch is running. Press Ctrl+C to stop."
echo "Job will run for up to 24 hours or until cancelled with: scancel $SLURM_JOB_ID"

# Save connection info to file
INFO_FILE="elasticsearch_connection_${SLURM_JOB_ID}.txt"
cat > ${INFO_FILE} << EOF
Elasticsearch Connection Information
=====================================
Job ID: $SLURM_JOB_ID
Started: $(date)
Hostname: ${HOSTNAME}
Port: ${ELASTIC_PORT}
URL: http://${HOSTNAME}:${ELASTIC_PORT}

SSH Port Forwarding Command:
ssh -L ${ELASTIC_PORT}:${HOSTNAME}:${ELASTIC_PORT} <your_username>@<cluster_login_node>

Then access locally at: http://localhost:${ELASTIC_PORT}
EOF

echo "Connection info saved to: ${INFO_FILE}"

# Monitor and keep alive
trap "echo 'Stopping Elasticsearch...'; udocker rm ${CONTAINER_NAME_UNIQUE}; exit 0" SIGTERM SIGINT

# Keep running
wait $ES_PID
