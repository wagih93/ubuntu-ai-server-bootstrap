# Phase 3 Runbook — Docker Engine and NVIDIA Container Toolkit

## Prerequisites

- Phase 2 acceptance checks have already passed.
- Host `nvidia-smi` succeeds before any container test.
- You reviewed:
  - `templates/phase3/docker/daemon.json`
  - `scripts/phase3-docker-probe.sh`
- You have an active SSH session and a second session/device available.

## Apply sequence

1. Install Docker Engine and Compose v2:

   ```bash
   sudo apt-get update
   sudo apt-get install docker.io docker-compose-v2
   sudo systemctl enable --now docker
   ```

2. Install NVIDIA Container Toolkit and configure Docker runtime:

   ```bash
   sudo apt-get install nvidia-container-toolkit
   sudo nvidia-ctk runtime configure --runtime=docker
   sudo systemctl restart docker
   ```

3. Back up daemon config and apply the reviewed template:

   ```bash
   sudo mkdir -p /var/backups/ubuntu-ai-server-bootstrap/phase3
   if [[ -f /etc/docker/daemon.json ]]; then
     sudo cp -a /etc/docker/daemon.json \
       /var/backups/ubuntu-ai-server-bootstrap/phase3/daemon.json.before
   fi
   sudo install -d -m 755 /etc/docker
   sudo install -m 644 templates/phase3/docker/daemon.json /etc/docker/daemon.json
   sudo systemctl restart docker
   ```

4. Configure NVIDIA runtime for Docker per reviewed toolkit instructions.
5. Run probe checks without and then with GPU test:

   ```bash
   ./scripts/phase3-docker-probe.sh --output-dir ./reports
   ./scripts/phase3-docker-probe.sh --run-gpu-test --output-dir ./reports
   ```

## Exact acceptance checks

```bash
docker version
docker compose version
docker run --rm --gpus all nvidia/cuda:12.4.1-base-ubuntu22.04 nvidia-smi
```

## Verification output

- Probe report exists at `./reports/phase3-docker-probe-*.txt`.
- `docker version` succeeds.
- `docker compose version` succeeds.
- Docker context does not include `tcp://` endpoints.
- Docker runtimes include `nvidia`.
- GPU container test succeeds with pinned image
  `nvidia/cuda:12.4.1-base-ubuntu22.04`.

## Failure symptoms

- Probe script exits non-zero with `FAIL:`.
- Docker service is not active.
- Compose v2 command fails.
- Docker daemon exposes TCP endpoint.
- NVIDIA runtime is missing from Docker runtimes.
- GPU container test fails.

## Rollback procedure

- Keep current SSH session open while reverting.
- Restore daemon config backup and restart Docker:

  ```bash
  sudo cp -a /var/backups/ubuntu-ai-server-bootstrap/phase3/daemon.json.before /etc/docker/daemon.json
  sudo systemctl restart docker
  ```

- Remove NVIDIA toolkit packages only if required by rollback plan.
- Rerun `./scripts/phase3-docker-probe.sh --output-dir ./reports`.

## Documented stop point

Stop Phase 3 immediately if:

- Docker daemon endpoint includes `tcp://`.
- `nvidia` runtime is missing after toolkit setup.
- GPU container test fails while host `nvidia-smi` succeeds.
- Any step requires privileged containers or Docker socket mounts.
