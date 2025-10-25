# 🚀 Simple Start - 2 Minutes to Deploy

## Your Image
```
yimikaade/wonderful:devops-stage-two
```

## One Command Deploy

```bash
chmod +x quick-deploy.sh && ./quick-deploy.sh
```

That's it! ✅

## What Just Happened?

1. ✅ Created `.env` with your image
2. ✅ Made all scripts executable  
3. ✅ Pulled Docker image from Docker Hub
4. ✅ Started nginx, blue, and green containers
5. ✅ Configured automatic failover

## Test It

```bash
# Test main endpoint
curl http://localhost:8080/version

# Test failover
./test-failover.sh
```

## Access Points

| Service | Port | URL |
|---------|------|-----|
| Nginx (public) | 8080 | http://localhost:8080 |
| Blue (direct) | 8081 | http://localhost:8081 |
| Green (direct) | 8082 | http://localhost:8082 |

## On EC2?

**Before deploying, open these ports in Security Group:**
- 8080 (Nginx - public access)
- 8081 (Blue - for chaos testing)
- 8082 (Green - for chaos testing)

Then access via:
```
http://YOUR_EC2_PUBLIC_IP:8080/version
```

## Manual Deploy (if quick-deploy doesn't work)

```bash
# 1. Create .env
cat > .env << 'EOF'
BLUE_IMAGE=yimikaade/wonderful:devops-stage-two
GREEN_IMAGE=yimikaade/wonderful:devops-stage-two
ACTIVE_POOL=blue
RELEASE_ID_BLUE=blue-v1.0.0
RELEASE_ID_GREEN=green-v1.0.0
PORT=3000
EOF

# 2. Make scripts executable
chmod +x *.sh

# 3. Deploy
./deploy.sh
```

## Test Failover

```bash
# Automated test
./test-failover.sh

# Manual test
curl -X POST http://localhost:8081/chaos/start?mode=error
curl http://localhost:8080/version  # Should show green
curl -X POST http://localhost:8081/chaos/stop
```

## View Logs

```bash
docker-compose logs -f
```

## Stop Everything

```bash
docker-compose down
```

## Need More Info?

- Full docs: [README.md](README.md)
- Deployment guide: [DEPLOYMENT_GUIDE.md](DEPLOYMENT_GUIDE.md)
- Troubleshooting: Run `./troubleshoot.sh`

---

**Deploy time: 2 minutes** ⚡
