# Deployment Checklist

Use this checklist to ensure your blue/green deployment meets all requirements.

## Pre-Deployment

- [ ] Docker and Docker Compose installed
- [ ] Ports 8080, 8081, 8082 available
- [ ] `envsubst` command available (from gettext package)
- [ ] `curl` installed for testing
- [ ] Container images available and accessible

## Configuration

- [ ] `.env` file created from `.env.example`
- [ ] `BLUE_IMAGE` set to valid image reference
- [ ] `GREEN_IMAGE` set to valid image reference
- [ ] `ACTIVE_POOL` set to `blue` or `green`
- [ ] `RELEASE_ID_BLUE` set to unique identifier
- [ ] `RELEASE_ID_GREEN` set to unique identifier
- [ ] `PORT` set if apps run on non-default port

## Deployment Steps

- [ ] Made all scripts executable: `chmod +x *.sh`
- [ ] Generated nginx config: `./setup.sh`
- [ ] Nginx config file `nginx.conf` created
- [ ] Started services: `docker-compose up -d`
- [ ] All containers running: `docker-compose ps`
- [ ] Blue app healthy on port 8081
- [ ] Green app healthy on port 8082
- [ ] Nginx proxy responding on port 8080

## Functional Requirements

### Baseline Operation
- [ ] `GET http://localhost:8080/version` returns 200
- [ ] Response includes `X-App-Pool` header with active pool name
- [ ] Response includes `X-Release-Id` header with correct release ID
- [ ] Consecutive requests consistently show active pool
- [ ] Headers match configuration in `.env`

### Direct App Access
- [ ] Blue app accessible: `http://localhost:8081/version`
- [ ] Green app accessible: `http://localhost:8082/version`
- [ ] Both apps return correct `X-App-Pool` header
- [ ] Both apps return correct `X-Release-Id` header
- [ ] Health endpoints work: `/healthz` on both apps

### Chaos Endpoints
- [ ] Blue chaos start: `POST http://localhost:8081/chaos/start?mode=error`
- [ ] Blue chaos stop: `POST http://localhost:8081/chaos/stop`
- [ ] Green chaos start: `POST http://localhost:8082/chaos/start?mode=error`
- [ ] Green chaos stop: `POST http://localhost:8082/chaos/stop`
- [ ] Chaos endpoints accessible directly (not through nginx)

### Failover Mechanism
- [ ] When active pool fails, traffic switches to backup automatically
- [ ] Failover happens within same client request (no failed requests)
- [ ] After chaos on active pool, next request returns 200
- [ ] After chaos on active pool, response shows backup pool
- [ ] Zero non-200 responses during failover period
- [ ] ≥95% of requests served from backup pool after failover
- [ ] Failover completes in under 10 seconds
- [ ] Headers from backup pool are correct

### Nginx Configuration
- [ ] Primary/backup upstream pattern configured
- [ ] `max_fails=1` set on primary server
- [ ] `fail_timeout=5s` (or shorter) set
- [ ] `backup` directive on standby server
- [ ] `proxy_connect_timeout` ≤ 3s
- [ ] `proxy_send_timeout` ≤ 3s
- [ ] `proxy_read_timeout` ≤ 3s
- [ ] `proxy_next_upstream` includes: error, timeout, http_500, http_502, http_503, http_504
- [ ] `proxy_next_upstream_tries` set to 2
- [ ] `proxy_next_upstream_timeout` set to 10s
- [ ] Headers not stripped (no `proxy_pass_request_headers off`)
- [ ] Headers properly forwarded to client

## Testing

### Automated Tests
- [ ] `./verify.sh` passes all checks
- [ ] `./test-failover.sh` passes all tests
- [ ] `./ci-test.sh` passes (if running CI validation)
- [ ] `make test` succeeds (if using Makefile)

### Manual Testing Checklist
- [ ] **Test 1**: Baseline shows active pool
  ```bash
  curl -i http://localhost:8080/version
  # Check X-App-Pool matches ACTIVE_POOL
  # Check X-Release-Id matches expected release
  ```

- [ ] **Test 2**: Trigger chaos on active pool
  ```bash
  # If blue is active:
  curl -X POST http://localhost:8081/chaos/start?mode=error
  # If green is active:
  curl -X POST http://localhost:8082/chaos/start?mode=error
  ```

- [ ] **Test 3**: Verify immediate failover
  ```bash
  curl -i http://localhost:8080/version
  # Should return 200
  # Should show backup pool in X-App-Pool
  # Should show backup release in X-Release-Id
  ```

- [ ] **Test 4**: Stability check (10 requests)
  ```bash
  for i in {1..10}; do
    curl -s -w "%{http_code}\n" http://localhost:8080/version -o /dev/null
  done
  # All should return 200
  ```

- [ ] **Test 5**: Stop chaos
  ```bash
  # Stop chaos on the pool where it was started
  curl -X POST http://localhost:8081/chaos/stop  # or 8082
  ```

- [ ] **Test 6**: Timeout mode chaos (optional)
  ```bash
  curl -X POST http://localhost:8081/chaos/start?mode=timeout
  curl http://localhost:8080/version  # Should still get 200 from backup
  curl -X POST http://localhost:8081/chaos/stop
  ```

## Compliance Verification

### Architecture Constraints
- [ ] Using Docker Compose (not Kubernetes/Swarm/service mesh)
- [ ] Using pre-built images (no `docker build` commands)
- [ ] No application code changes
- [ ] No image rebuilds
- [ ] Nginx placed in front of applications
- [ ] Blue exposed on 8081 for direct chaos testing
- [ ] Green exposed on 8082 for direct chaos testing
- [ ] Nginx exposed on 8080 as main entry point

### Configuration Requirements
- [ ] All configuration via `.env` file
- [ ] Nginx config templated with `envsubst`
- [ ] `ACTIVE_POOL` variable controls routing
- [ ] Image references parameterized
- [ ] Release IDs parameterized
- [ ] Port parameterized (optional)
- [ ] No hardcoded values in config files

### Behavioral Requirements
- [ ] Normal state: all traffic to active pool
- [ ] On failure: automatic switch to backup
- [ ] Failed requests retried within same client request
- [ ] Active pool is primary by default
- [ ] Backup pool only receives traffic when primary fails
- [ ] App headers forwarded unchanged
- [ ] No request takes more than 10 seconds

## Documentation

- [ ] README.md present and complete
- [ ] QUICKSTART.md present (optional but recommended)
- [ ] .env.example present with all variables
- [ ] Scripts documented in README
- [ ] Architecture diagram included (optional)
- [ ] Troubleshooting section in README
- [ ] Endpoint documentation clear

## Scripts and Tools

- [ ] `setup.sh` - Generates nginx config
- [ ] `deploy.sh` - Full deployment automation
- [ ] `test-failover.sh` - Automated failover testing
- [ ] `verify.sh` - Quick health check (optional)
- [ ] `troubleshoot.sh` - Diagnostic tool (optional)
- [ ] `ci-test.sh` - CI validation suite (optional)
- [ ] `Makefile` - Convenience commands (optional)
- [ ] All scripts executable (`chmod +x`)

## CI/Grader Requirements

The grader expects:

- [ ] Can set variables in `.env` file
- [ ] Can run `./setup.sh` to generate config
- [ ] Can run `docker-compose up -d` to start services
- [ ] Nginx available at `http://localhost:8080`
- [ ] Blue available at `http://localhost:8081`
- [ ] Green available at `http://localhost:8082`
- [ ] Baseline requests return 200 with correct headers
- [ ] Can trigger chaos via direct port access
- [ ] Failover happens automatically
- [ ] Zero failed requests during failover
- [ ] ≥95% requests from backup after chaos
- [ ] Headers match expected pool and release

## Performance Metrics

- [ ] Failure detection: < 5 seconds
- [ ] Failover time: Instant (same request)
- [ ] Client impact: 0 failed requests
- [ ] Backup pool utilization after failover: ≥95%
- [ ] Request timeout: < 10 seconds
- [ ] Health check interval: ≤ 10 seconds

## Security Considerations (Optional)

- [ ] Container images from trusted registry
- [ ] No sensitive data in environment variables
- [ ] Logs don't contain secrets
- [ ] Network isolation between containers
- [ ] Rate limiting configured (if needed)
- [ ] HTTPS configured (if needed for production)

## Final Validation

Run complete test suite:

```bash
# Quick verification
./verify.sh

# Comprehensive failover test
./test-failover.sh

# CI-style validation
./ci-test.sh

# Manual smoke test
curl http://localhost:8080/version
```

Expected results:
- ✓ All automated tests pass
- ✓ No failed requests during testing
- ✓ Failover completes successfully
- ✓ Headers are correct throughout
- ✓ Services recover after chaos stops

## Sign-off

- [ ] All checklist items completed
- [ ] All tests passing
- [ ] Documentation reviewed
- [ ] Ready for grader/CI pipeline
- [ ] Deployment reproducible from clean state

---

**Status**: [ ] Ready for Production / [ ] Needs Review / [ ] In Progress

**Tested by**: _________________

**Date**: _________________

**Notes**: 
_____________________________________________________________
_____________________________________________________________
_____________________________________________________________
