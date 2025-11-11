## Portable Elasticsearch (Docker Compose & Slurm/udocker)

This guide shows two ways to run Elasticsearch in this repo: (1) Docker Compose locally, and (2) Makefile with udocker on a Slurm cluster. Vietnamese version is available [here](README_vi.md).

### Prerequisites

- Linux, Bash shell
- Create a `.env` at the repo root (see example below)
- For Docker Compose: Docker and Docker Compose
- For Slurm: Docker is not required; the script installs udocker if needed

### .env example

```bash
ELASTIC_VERSION=8.13.4
ELASTIC_SECURITY=true
ELASTIC_PASSWORD=changeme
CONTAINER_NAME=elastic_stack
ELASTIC_PORT=9200
ELASTIC_USERNAME=elastic
```

Notes:
- With `ELASTIC_SECURITY=true`, the default username is `elastic` and the password is `ELASTIC_PASSWORD`.
- With Docker Compose, Kibana is exposed on port 5601.

---

## Method 1: Docker Compose (local)

1) Ensure Docker + Docker Compose is installed.

2) Ensure `.env` is created as above.

3) Start the stack:

```bash
docker compose up -d
```

4) Health check:

```bash
# Security disabled
curl http://localhost:${ELASTIC_PORT}

# Security enabled
curl -u ${ELASTIC_USERNAME}:${ELASTIC_PASSWORD} http://localhost:${ELASTIC_PORT}
```

5) Open Kibana at http://localhost:5601 (use `elastic` + password if security enabled).

6) Stop and remove:

```bash
docker compose down
```

---

## Method 2: Slurm with udocker (via Makefile)

Convenient Makefile targets are provided. No Docker required on compute nodes; udocker is installed on demand.

- Install udocker (first time) and submit the Elasticsearch job:

```bash
make install-udocker
make submit
```

or 

```bash
make run
```

- Watch status and logs:

```bash
make status
make logs
```

- Get connection info (hostname, port, URL, credentials if any):

```bash
make login
```

- Quick checks:

```bash
make info
make test
```

- Stop and clean up:

```bash
make stop
make clean
```

SSH tunnel suggestion (access ES on a compute node from your laptop):

```bash
ssh -L ${ELASTIC_PORT}:<HOST_FROM_make_login>:${ELASTIC_PORT} <username>@<cluster_login_node>

curl http://localhost:${ELASTIC_PORT}
```

Default Slurm resources in `run_elasticsearch.sbatch`:

```bash
#SBATCH --time=24:00:00
#SBATCH --mem=8G
#SBATCH --cpus-per-task=4
```

Per-job data is stored at `${HOME}/tmp/volumes/elasticsearch_${SLURM_JOB_ID}`.

---

## Verify with Python (optional)

1) Install dependencies:

```bash
pip install -r requirement.txt
```

2) Ensure `.env` contains these for your running ES:

```bash
ELASTIC_PORT=9200
ELASTIC_USERNAME=elastic
ELASTIC_PASSWORD=changeme
```

3) Run the sample tests:

```bash
pytest test_index_es.py
```

Note: Tests currently always use basic auth; keep `ELASTIC_SECURITY=true` and set credentials accordingly.

---

## Troubleshooting

- Cannot reach ES:
	- Verify the port mapping and whether the port is already in use
	- On Slurm: `make status`, `make logs`
	- If security is enabled: try `curl -u elastic:...`

- Kibana not ready: wait a bit after ES is up; check container logs.

- Python client version: `requirement.txt` pins `elasticsearch==7.13.4`. It works with the sample tests; if you need newer 8.x features, consider upgrading the client accordingly.
