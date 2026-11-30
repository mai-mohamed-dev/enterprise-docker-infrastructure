# Enterprise Docker Infrastructure — Secure Multi-Container Java Application

A production-hardened, five-container Java web application stack managed by Docker Compose.
Built on the **vprofile** application, this stack demonstrates:
isolated networks, Docker Secrets, read-only filesystems, least-privilege users,
resource limits, condition-based health monitoring, persistent storage, and restart policies.

---

## Architecture

```
  Internet
     │  :80
     ▼
 ┌────────┐  frontend  ┌──────────┐       backend (internal: true)
 │ nginx  │ ─────────► │  tomcat  │ ──┬──────────────────────────┐
 └────────┘            └──────────┘   │                          │
                                      ├──► ┌──────────┐          │
                                      │    │ mariadb  │ (db01)   │
                                      │    └──────────┘          │
                                      ├──► ┌────────────┐        │
                                      │    │ memcached  │ (mc01) │
                                      │    └────────────┘        │
                                      └──► ┌──────────┐          │
                                           │ rabbitmq │ (rmq01)  │
                                           └──────────┘──────────┘
```

| Service | Image | UID:GID | Network(s) | RAM | CPU |
|---|---|---|---|---|---|
| nginx | `nginx:1.27-alpine` | `101:101` | frontend | 128m | 0.25 |
| tomcat | `tomcat:9-jdk11-temurin` | `10001:10001` | frontend + backend | 768m | 1.00 |
| mariadb | `mariadb:10.11` | `999:999` | backend (db01) | 512m | 0.50 |
| memcached | `memcached:1.6-alpine` | `11211:11211` | backend (mc01) | 128m | 0.25 |
| rabbitmq | `rabbitmq:3.13-management-alpine` | `999:999` | backend (rmq01) | 512m | 0.50 |

---

## Implementation Phases & Deliverables

The project is structured into six sequential phases adhering to enterprise DevOps standards:

### Phase 1: Environment Preparation
* **Tasks:**
  1. Prepare Linux virtual machine (CentOS Stream 9 via `Vagrantfile`).
  2. Install Docker Engine (`Environment_Preparation.sh`).
  3. Install Docker Compose plugin (`docker-compose-plugin`).
  4. Verify Docker functionality (`docker version && docker compose version`).
  5. Prepare application source code / WAR bundle (`vprofile-v2.war`).
  6. Create project directory structure.
* **Deliverable:** Functional, verified Docker host.

### Phase 2: Application Containerization
* **Tasks:**
  1. Create Tomcat Dockerfile (`tomcat/DockerFile`, non-root UID 10001, exploded WAR).
  2. Package Java application into `/usr/local/tomcat/webapps/ROOT`.
  3. Create NGINX Dockerfile & configuration (`nginx/DockerFile`, `nginx/vproapp.conf`).
  4. Configure MariaDB (`mariadb/DockerFile`, `mariadb/init.sql`, schema seed).
  5. Configure Memcached (`memcached/DockerFile`, UDP disabled, memory allocation).
  6. Configure RabbitMQ (`rabbitmq/DockerFile`, secret entrypoint wrapper).
  7. Build custom Docker images (`docker compose build --pull`).
  8. Validate individual container functionality.
* **Deliverable:** Five functional containerized services.

### Phase 3: Docker Compose Deployment
* **Tasks:**
  1. Create `docker-compose.yml`.
  2. Define five services (`nginx`, `tomcat`, `mariadb`, `memcached`, `rabbitmq`).
  3. Configure bridge networks (`frontend` and `backend` with `internal: true`).
  4. Configure persistent volumes (`db_data` and `rabbitmq_data`).
  5. Configure application environment variables via `.env.example` and `docker-compose.yml`.
  6. Configure service dependencies with health check conditions (`service_healthy`).
  7. Deploy infrastructure (`docker compose up -d --build`).
* **Deliverable:** Fully operational multi-container application.

### Phase 4: Container Security Hardening
* **Tasks:**
  1. Configure non-root execution (UIDs: nginx 101, tomcat 10001, mariadb 999, memcached 11211, rabbitmq 999).
  2. Remove unnecessary Linux capabilities (`cap_drop: [ALL]`; `NET_BIND_SERVICE` restored only for NGINX).
  3. Prevent privilege escalation (`security_opt: - no-new-privileges:true`).
  4. Configure read-only root filesystems (`read_only: true` + scoped `tmpfs` mounts).
  5. Secure service credentials using Docker Secrets (`/run/secrets/`).
  6. Restrict container network access (backend network has `internal: true`; no host port published except NGINX :80).
  7. Configure resource limits (`mem_limit` and `cpus` on every container).
  8. Verify container permissions (`docker compose exec <svc> id`).
* **Deliverable:** Hardened container environment.

### Phase 5: Health Monitoring and Reliability
* **Tasks:**
  1. Configure NGINX health checks (`wget http://127.0.0.1/healthz`).
  2. Configure Tomcat health checks (`curl http://127.0.0.1:8080/login`, `start_period: 90s`).
  3. Configure MariaDB health checks (`healthcheck.sh --connect --innodb_initialized`).
  4. Configure Memcached health checks (`nc 127.0.0.1 11211 VERSION ping`).
  5. Configure RabbitMQ health checks (`rabbitmq-diagnostics -q ping`).
  6. Configure restart policies (`restart: unless-stopped`).
  7. Test service dependency handling (`condition: service_healthy`).
  8. Validate resource consumption (`docker stats`).
* **Deliverable:** Healthy and recoverable container infrastructure.

### Phase 6: Testing and Validation
* **Automated by:** `./Phase6_Validation.sh`
* **Tasks:**
  1. Verify HTTP access through NGINX (:80).
  2. Verify NGINX-to-Tomcat connectivity (reverse proxy traffic flow).
  3. Verify Tomcat-to-MariaDB connectivity.
  4. Verify Tomcat-to-Memcached connectivity.
  5. Verify Tomcat-to-RabbitMQ connectivity.
  6. Verify non-root execution across all 5 containers (UID != 0).
  7. Verify container health checks (`healthy` status on all 5 containers).
  8. Verify persistent data storage (data surviving container recreation).
  9. Verify network isolation (backend isolated from public internet & frontend).
  10. Test container restart behavior (abrupt process kill recovery).
* **Deliverable:** Validated, production-ready application deployment.

---

## Security Model

| Layer | Implementation |
|---|---|
| Non-root users | Every container runs as a dedicated UID (`101` / `999` / `10001` / `11211`) |
| Capability drops | `cap_drop: [ALL]` on every service; only nginx gets back `NET_BIND_SERVICE` |
| Privilege escalation | `no-new-privileges: true` on every service |
| Read-only filesystem | `read_only: true` + `tmpfs` for each writable directory |
| Secrets | Docker Secrets (`/run/secrets/`) — never plaintext env vars for passwords |
| Network isolation | `backend` network is `internal: true` (no internet egress) |
| Resource limits | `mem_limit` + `cpus` on every service |
| Restart policy | `restart: unless-stopped` on every service |

---

## Prerequisites

- Docker Engine ≥ 24.0
- Docker Compose plugin ≥ 2.20
- Internet access during initial build (to clone `https://github.com/hkhcoder/vprofile-project.git` via Maven multi-stage build)

---

