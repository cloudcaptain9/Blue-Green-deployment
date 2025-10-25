# Quick Deployment Guide

## Your Specific Setup

You're using the image: `yimikaade/wonderful:devops-stage-two` for both blue and green.

This is a **single-image deployment** where:
- Blue container gets `APP_POOL=blue`
- Green container gets `APP_POOL=green`
- The same image behaves differently based on environment variables

## 🚀 Rapid Deployment Steps

### Step 1: Create .env file (30 seconds)

```bash
cat > .env << 'EOF'
BLUE_IMAGE=yimikaade/wonderful:devops-stage-two
GREEN_IMAGE=yimikaade/wonderful:devops-stage-two
ACTIVE_POOL=blue
RELEASE_ID_BLUE=blue-v1.0.0
RELEASE_ID_GREEN=green-v1.0.0
PORT=3000
EOF
```

### Step 2: Make scripts executable (5 seconds)

```bash
chmod +x *.sh
```

### Step 3: Deploy (60 seconds)

```bash
./deploy.sh
```

### Step 4: Verify (10 seconds)

```bash
# Test nginx endpoint
curl http://localhost:8080/version

# Expected output should show:
# X-App-Pool: blue
# X-Release-Id: blue-v1.0.0
```

### Step 5: Test failover (30 seconds)

```bash
./test-failover.sh
```

## 📋 Complete Command Sequence

Copy and paste this entire block:

```bash
# Create .env
cat > .env << 'EOF'
BLUE_IMAGE=yimikaade/wonderful:devops-stage-two
GREEN_IMAGE=yimikaade/wonderful:devops-stage-two
ACTIVE_POOL=blue
RELEASE_ID_BLUE=blue-v1.0.0
RELEASE_ID_GREEN=green-v1.0.0
PORT=3000
EOF

# Make scripts executable
chmod +x *.sh

# Deploy
./deploy.sh

# Verify
echo "Testing nginx endpoint..."
curl -i http://localhost:8080/version

echo -e "\nTesting blue direct..."
curl -i http://localhost:8081/version

echo -e "\nTesting green direct..."
curl -i http://localhost:8082/version
```

## 🌐 For EC2 Deployment

### Complete EC2 Setup Script

```bash
#!/bin/bash

# SSH to your EC2 first, then run this:

# Update and install Docker (if needed)
sudo apt update
sudo apt install -y docker.io docker-compose git curl
sudo usermod -aG docker ubuntu

# Logout and login again, or run:
newgrp docker

# Create project directory
cd ~
mkdir -p blue-green-deployment
cd blue-green-deployment

# Clone your repository (after you push to GitHub)
# git clone https://github.com/yourusername/your-repo.git .

# Or if files are already here, create .env
cat > .env << 'EOF'
BLUE_IMAGE=yimikaade/wonderful:devops-stage-two
GREEN_IMAGE=yimikaade/wonderful:devops-stage-two
ACTIVE_POOL=blue
RELEASE_ID_BLUE=blue-v1.0.0
RELEASE_ID_GREEN=green-v1.0.0
PORT=3000
EOF

# Make scripts executable
chmod +x *.sh

# Deploy
./deploy.sh

# Get EC2 public IP
EC2_IP=$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4)

echo "========================================="
echo "Deployment complete!"
echo "========================================="
echo ""
echo "Access your service at:"
echo "  http://$EC2_IP:8080/version"
echo ""
echo "Direct access:"
echo "  Blue:  http://$EC2_IP:8081/version"
echo "  Green: http://$EC2_IP:8082/version"
echo ""
echo "Security Group: Ensure ports 8080-8082 are open"
echo "========================================="
```

## 🔐 EC2 Security Group

Make sure your EC2 security group has these inbound rules:

| Type | Protocol | Port Range | Source | Description |
|------|----------|------------|--------|-------------|
| Custom TCP | TCP | 8080 | 0.0.0.0/0 | Nginx proxy |
| Custom TCP | TCP | 8081 | Your IP | Blue direct |
| Custom TCP | TCP | 8082 | Your IP | Green direct |
| SSH | TCP | 22 | Your IP | SSH access |

## 🧪 Testing Scenarios

### Test 1: Baseline
```bash
# Should return blue
curl http://localhost:8080/version | grep -i "x-app-pool"
```

### Test 2: Trigger Chaos on Blue
```bash
# Induce errors
curl -X POST http://localhost:8081/chaos/start?mode=error

# Verify failover to green
curl http://localhost:8080/version | grep -i "x-app-pool"
# Should now show green
```

### Test 3: Stop Chaos
```bash
curl -X POST http://localhost:8081/chaos/stop
```

### Test 4: Automated Full Test
```bash
./test-failover.sh
# Should pass all tests with 0 failures
```

## 📊 Expected Test Results

```
=== Blue/Green Failover Test ===

Test 1: Baseline Test
Testing http://localhost:8080/version...
  HTTP Code: 200
  X-App-Pool: blue
  X-Release-Id: blue-v1.0.0
  ✓ PASS

Test 2: Inducing Chaos on blue...
  Triggering chaos at http://localhost:8081/chaos/start?mode=error...
  Chaos triggered successfully

Test 3: Verify Failover to Backup Pool (green)
Testing http://localhost:8080/version...
  HTTP Code: 200
  X-App-Pool: green
  X-Release-Id: green-v1.0.0
  ✓ PASS

Test 4: Stability Test (10 consecutive requests)
  Request 1: ✓ HTTP 200 from green
  Request 2: ✓ HTTP 200 from green
  Request 3: ✓ HTTP 200 from green
  Request 4: ✓ HTTP 200 from green
  Request 5: ✓ HTTP 200 from green
  Request 6: ✓ HTTP 200 from green
  Request 7: ✓ HTTP 200 from green
  Request 8: ✓ HTTP 200 from green
  Request 9: ✓ HTTP 200 from green
  Request 10: ✓ HTTP 200 from green

Results:
  Total requests: 10
  Successful (200): 10
  From backup pool (green): 10
  Failed: 0

✓ PASS: All tests passed!
  - 0 failed requests
  - 100% from backup pool (≥95% required)

=== All Failover Tests Passed ===
```

## 🎯 One-Liner Deployment

For absolute speed, run this single command:

```bash
cat > .env << 'EOF'
BLUE_IMAGE=yimikaade/wonderful:devops-stage-two
GREEN_IMAGE=yimikaade/wonderful:devops-stage-two
ACTIVE_POOL=blue
RELEASE_ID_BLUE=blue-v1.0.0
RELEASE_ID_GREEN=green-v1.0.0
PORT=3000
EOF
chmod +x *.sh && ./deploy.sh && ./test-failover.sh
```

## 📦 Image Details

Your image: `yimikaade/wonderful:devops-stage-two`

This image should:
- ✅ Listen on port specified by `PORT` env var (default 3000)
- ✅ Read `APP_POOL` env var and return it in `X-App-Pool` header
- ✅ Read `RELEASE_ID` env var and return it in `X-Release-Id` header
- ✅ Implement `/version`, `/healthz`, `/chaos/*` endpoints

## 🚨 Troubleshooting

### Image Pull Issues
```bash
# Verify you can pull the image
docker pull yimikaade/wonderful:devops-stage-two

# Check image details
docker images | grep wonderful
```

### Port Issues
```bash
# Check if ports are available
sudo netstat -tulpn | grep -E '8080|8081|8082'

# Or
sudo lsof -i :8080
sudo lsof -i :8081
sudo lsof -i :8082
```

### Service Not Starting
```bash
# Check logs
docker-compose logs

# Check specific service
docker-compose logs blue_app
docker-compose logs green_app
docker-compose logs nginx

# Restart everything
docker-compose down
./deploy.sh
```

## ✅ Validation Checklist

- [ ] `.env` file created with correct image
- [ ] Scripts are executable (`chmod +x *.sh`)
- [ ] Docker and Docker Compose installed
- [ ] Ports 8080-8082 available
- [ ] `./deploy.sh` completes successfully
- [ ] `curl http://localhost:8080/version` returns 200
- [ ] Response shows `X-App-Pool: blue`
- [ ] `./test-failover.sh` passes all tests
- [ ] EC2 security group allows ports (if on EC2)

## 🎉 Success!

If all tests pass, you're ready to:
1. ✅ Push to GitHub
2. ✅ Submit for grading
3. ✅ Demo the failover

Your deployment time: **~2 minutes** ⚡
