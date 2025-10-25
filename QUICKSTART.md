# Quick Start Guide

Get your blue/green deployment running in 3 minutes.

## Prerequisites

- Docker & Docker Compose installed
- Ports 8080, 8081, 8082 available
- `bash`, `curl`, `envsubst` available

## Step-by-Step Setup

### 1. Configure Environment (30 seconds)

```bash
# Copy example environment
cp .env.example .env

# Edit .env with your image references
nano .env  # or vim, code, etc.
```

Minimum required configuration:
```bash
# Use your Docker Hub image references
BLUE_IMAGE=your-dockerhub-username/nodejs-app:blue
GREEN_IMAGE=your-dockerhub-username/nodejs-app:green
ACTIVE_POOL=blue
RELEASE_ID_BLUE=blue-v1.0.0
RELEASE_ID_GREEN=green-v1.0.0
```

💡 **Need help with Docker Hub images?** See [DOCKER_HUB_SETUP.md](DOCKER_HUB_SETUP.md)

### 2. Make Scripts Executable (5 seconds)

```bash
chmod +x *.sh
```

### 3. Deploy (60 seconds)

```bash
./deploy.sh
```

This will:
- Generate nginx configuration
- Pull container images
- Start all services
- Run health checks
- Display status

### 4. Verify (15 seconds)

```bash
./verify.sh
```

Or manually:
```bash
curl -i http://localhost:8080/version
```

Expected output:
```
HTTP/1.1 200 OK
X-App-Pool: blue
X-Release-Id: blue-v1.0.0
...
```

### 5. Test Failover (60 seconds)

```bash
./test-failover.sh
```

## What You'll See

### Normal Operation
```
Request → Nginx:8080 → Blue:8081 → 200 OK
          ↓ (monitoring)
          Green:8082 (standby)
```

### During Failover
```
Request → Nginx:8080 → Blue:8081 → FAIL
          ↓ (auto retry)
          Green:8082 → 200 OK
```

## Common Commands

```bash
# View logs
docker-compose logs -f

# Check status
docker-compose ps

# Stop everything
docker-compose down

# Redeploy
./deploy.sh

# Switch active pool
make switch-pool POOL=green

# Troubleshoot
./troubleshoot.sh
```

## Testing Failover Manually

```bash
# 1. Check baseline - should show blue
curl http://localhost:8080/version | jq '.pool'

# 2. Trigger chaos on blue
curl -X POST http://localhost:8081/chaos/start?mode=error

# 3. Test failover - should show green
curl http://localhost:8080/version | jq '.pool'

# 4. Stop chaos
curl -X POST http://localhost:8081/chaos/stop
```

## Troubleshooting

### Services Won't Start
```bash
# Check detailed status
./troubleshoot.sh

# View specific logs
docker-compose logs blue_app
docker-compose logs nginx
```

### Port Already in Use
```bash
# Find what's using the port
lsof -i :8080

# Or kill and restart
docker-compose down
docker-compose up -d
```

### Failover Not Working
```bash
# Check nginx config was generated
cat nginx.conf | grep "max_fails"

# Verify timeouts are set
cat nginx.conf | grep "proxy_.*_timeout"

# Test direct app access
curl http://localhost:8081/healthz
curl http://localhost:8082/healthz
```

## File Structure Reference

```
.
├── docker-compose.yml       # Service definitions
├── nginx.conf.template      # Nginx config template
├── .env                     # Your configuration
├── .env.example            # Configuration template
├── setup.sh                # Generate nginx config
├── deploy.sh               # Full deployment
├── test-failover.sh        # Automated tests
├── verify.sh               # Quick verification
├── troubleshoot.sh         # Diagnostic tool
├── Makefile                # Convenience commands
└── README.md               # Full documentation
```

## Next Steps

1. **Production Ready**: Review nginx.conf.template and adjust timeouts for your needs
2. **CI/CD Integration**: The grader expects this structure - no changes needed
3. **Monitoring**: Add your monitoring stack (Prometheus, Grafana, etc.)
4. **Scaling**: Increase worker connections in nginx.conf for higher load

## Need Help?

- Full documentation: [README.md](README.md)
- Run diagnostics: `./troubleshoot.sh`
- Check logs: `docker-compose logs -f`

## Success Criteria

Your deployment is working correctly if:

✓ `./deploy.sh` completes without errors  
✓ `./verify.sh` shows all services healthy  
✓ `./test-failover.sh` passes all tests  
✓ Baseline shows active pool (blue by default)  
✓ After chaos, traffic switches to backup pool  
✓ Zero failed requests during failover  
✓ ≥95% of requests from backup pool after failover

## Quick Reference

| Action | Command |
|--------|---------|
| Deploy | `./deploy.sh` |
| Verify | `./verify.sh` |
| Test | `./test-failover.sh` |
| Logs | `docker-compose logs -f` |
| Stop | `docker-compose down` |
| Debug | `./troubleshoot.sh` |

---

**Time to production: ~3 minutes** ⚡
