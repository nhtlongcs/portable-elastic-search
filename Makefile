.PHONY: help submit status logs stop clean info test setup

# Load environment variables from .env file
include .env
export

# Default target
help:
	@echo "======================================"
	@echo "Elasticsearch on Slurm with udocker"
	@echo "======================================"
	@echo ""
	@echo "Available commands:"
	@echo "  make setup      - Setup udocker (first time only)"
	@echo "  make submit     - Submit Elasticsearch job to Slurm"
	@echo "  make status     - Check job status"
	@echo "  make info       - Get connection info from latest job"
	@echo "  make logs       - Show job logs (tail -f)"
	@echo "  make stop       - Stop running job"
	@echo "  make clean      - Clean up containers and volumes"
	@echo "  make test       - Test Elasticsearch connection"
	@echo "  make all        - Submit and show info"
	@echo ""
	@echo "Configuration (.env):"
	@echo "  ELASTIC_VERSION: $(ELASTIC_VERSION)"
	@echo "  ELASTIC_PORT:    $(ELASTIC_PORT)"
	@echo "  ELASTIC_SECURITY: $(ELASTIC_SECURITY)"
	@echo ""

# Setup udocker for first time use
install-udocker:
	@echo "Setting up udocker..."
	@bash -c 'export UDOCKER_DIR=$${HOME}/.udocker; \
	export PATH=$${UDOCKER_DIR}/bin:$${PATH}; \
	if [ ! -d "$${UDOCKER_DIR}" ]; then \
		echo "Installing udocker..."; \
		mkdir -p $${HOME}/tmp; \
		curl https://download.udocker.eu/udocker-1.3.10.tar.gz -o $${HOME}/tmp/udocker.tar.gz; \
		tar xzvf $${HOME}/tmp/udocker.tar.gz -C $${HOME}; \
		mkdir -p $${UDOCKER_DIR}/bin; \
		mv $${HOME}/udocker $${UDOCKER_DIR}/bin/; \
		chmod +x $${UDOCKER_DIR}/bin/udocker; \
		$${UDOCKER_DIR}/bin/udocker install; \
		echo "✓ udocker installed successfully"; \
	else \
		echo "✓ udocker already installed"; \
	fi'

# Submit job to Slurm
submit:
	@echo "Submitting Elasticsearch job to Slurm..."
	@sbatch run_elasticsearch.sbatch
	@echo ""
	@echo "Use 'make status' to check job status"
	@echo "Use 'make info' to get connection details"

# Check job status
status:
	@echo "Checking Slurm job status..."
	@squeue -u $$USER -n elasticsearch -o "%.18i %.9P %.30j %.8u %.8T %.10M %.9l %.6D %R"
	@echo ""
	@if [ -f .job_id ]; then \
		JOB_ID=$$(cat .job_id); \
		echo "Latest Job ID: $$JOB_ID"; \
		if [ -f "elasticsearch_$${JOB_ID}.log" ]; then \
			echo "Log file: elasticsearch_$${JOB_ID}.log"; \
		fi; \
	fi

# Get connection login info
login:
	@echo "Getting connection information..."
	@if [ -f .job_id ]; then \
		JOB_ID=$$(cat .job_id); \
		LOG_FILE="elasticsearch_$${JOB_ID}.log"; \
		if [ -f "$$LOG_FILE" ]; then \
			echo ""; \
			grep -A 10 "Access Information:" $$LOG_FILE | tail -n 10; \
			echo ""; \
			echo "Log file: $$LOG_FILE"; \
		else \
			echo "Log file not found: $$LOG_FILE"; \
			echo "Job may still be pending..."; \
		fi; \
	else \
		echo "No job ID found. Please submit a job first with 'make submit'"; \
	fi

# Show logs in real-time
logs:
	@if [ -f .job_id ]; then \
		JOB_ID=$$(cat .job_id); \
		LOG_FILE="elasticsearch_$${JOB_ID}.log"; \
		if [ -f "$$LOG_FILE" ]; then \
			echo "Tailing log file: $$LOG_FILE"; \
			echo "Press Ctrl+C to stop"; \
			echo ""; \
			tail -f $$LOG_FILE; \
		else \
			echo "Log file not found: $$LOG_FILE"; \
			echo "Job may still be pending..."; \
		fi; \
	else \
		echo "No job ID found. Please submit a job first with 'make submit'"; \
	fi

# Stop the job
stop:
	CONTAINER_NAME_UNIQUE=$$CONTAINER_NAME-$$SLURM_JOB_ID
	@echo "Stopping Elasticsearch job..."
	@if [ -f .job_id ]; then \
		JOB_ID=$$(cat .job_id); \
		scancel $$JOB_ID; \
		udocker rm $$CONTAINER_NAME_UNIQUE || true; \
		echo "✓ Job $$JOB_ID cancelled"; \
		rm -f .job_id; \
	else \
		echo "No job ID found. Checking for running jobs..."; \
		squeue -u $$USER -n elasticsearch -o "%.18i" | tail -n +2 | xargs -r scancel; \
		echo "✓ All elasticsearch jobs cancelled"; \
	fi

# Clean up containers and volumes
clean:
	@echo "Cleaning up..."
	@bash -c 'export UDOCKER_DIR=$${HOME}/.udocker; \
	export PATH=$${UDOCKER_DIR}/bin:$${PATH}; \
	if command -v udocker &> /dev/null; then \
		echo "Removing udocker containers..."; \
		udocker ps -a | grep elastic_stack | awk "{print \$$1}" | xargs -r udocker rm; \
		echo "✓ Containers removed"; \
	fi'
	@echo "Removing log files..."
	@rm -f elasticsearch_*.log elasticsearch_*.err
	@echo "Removing job ID file..."
	@rm -f .job_id
	@echo "Cleaning volumes (keeping data)..."
	@echo "To remove data volumes, manually delete: ./volumes/ or ${HOME}/tmp/volumes/"
	@echo "✓ Cleanup complete"

# Test Elasticsearch connection
test:
	@echo "Testing Elasticsearch connection..."
	@echo "Test command:"
	@if [ -f .job_id ]; then \
		JOB_ID=$$(cat .job_id); \
		LOG_FILE="elasticsearch_$${JOB_ID}.log"; \
		if [ -f "$$LOG_FILE" ]; then \
			HOSTNAME=$$(grep "Hostname:" $$LOG_FILE | awk '{print $$2}' | tail -1); \
			PORT=$$(grep "Port:" $$LOG_FILE | awk '{print $$2}' | tail -1); \
			if [ ! -z "$$HOSTNAME" ] && [ ! -z "$$PORT" ]; then \
				echo "Testing connection to http://$$HOSTNAME:$$PORT"; \
				echo ""; \
				if [ "$(ELASTIC_SECURITY)" = "true" ]; then \
					echo "curl -u elastic:$(ELASTIC_PASSWORD) http://$$HOSTNAME:$$PORT"; \
					curl -u elastic:$(ELASTIC_PASSWORD) http://$$HOSTNAME:$$PORT; \
				else \
					echo "curl http://$$HOSTNAME:$$PORT"; \
					curl http://$$HOSTNAME:$$PORT; \
				fi; \
				echo ""; \
			else \
				echo "Could not find hostname/port in log file"; \
			fi; \
		else \
			echo "Log file not found"; \
		fi; \
	else \
		echo "No job ID found"; \
	fi

# Submit and show info
run: submit
	@sleep 5
	@make status
	@echo ""
	@echo "Waiting for job to start (this may take a minute)..."
	@echo "Use 'make logs' to watch the startup process"
	@echo "Use 'make info' to get connection details once started"

# Quick status check
info:
	@echo "Quick status check:"
	@echo ""
	@squeue -u $$USER -n elasticsearch
	@echo ""
	@make login
