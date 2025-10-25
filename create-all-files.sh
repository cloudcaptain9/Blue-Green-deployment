#!/bin/bash

# This script creates ALL required files for blue/green deployment
# Run this after: mkdir blue-green && cd blue-green

echo "Creating all project files..."
echo ""

# 1. docker-compose.yml
cat > docker-compose.yml << 'DOCKER_COMPOSE_EOF'
version: '3.8'

services:
  nginx:
    image: nginx:alpine
    container_name: nginx_proxy
    ports:
      - "8080:80"
    volumes:
      - ./nginx.conf:/etc/nginx/nginx.conf:ro
    depends_on:
      - blue_app
      - green_app
    networks:
      - app_network
    restart: unless-stopped

  blue_app:
    image: ${BLUE_IMAGE}
    container_name: blue_app
    ports:
      - "8081:${PORT:-3000}"
    environment:
      - APP_POOL=blue
      - RELEASE_ID=${RELEASE_ID_BLUE}
      - PORT=${PORT:-3000}
    networks:
      - app_network
    restart: unless-stopped
    healthcheck:
      test: ["CMD", "wget", "--spider", "-q", "http://localhost:${PORT:-3000}/healthz"]
      interval: 5s
      timeout: 3s
      retries: 3
      start_period: 10s

  green_app:
    image: ${GREEN_IMAGE}
    container_name: green_app
    ports:
      - "8082:${PORT:-3000}"
    environment:
      - APP_POOL=green
      - RELEASE_ID=${RELEASE_ID_GREEN}
      - PORT=${PORT:-3000}
    networks:
      - app_network
    restart: unless-stopped
    healthcheck:
      test: ["CMD", "wget", "--spider", "-q", "http://localhost:${PORT:-3000}/healthz"]
      interval: 5s
      timeout: 3s
      retries: 3
      start_period: 10s

networks:
  app_network:
    driver: bridge
DOCKER_COMPOSE_EOF

echo "✓ docker-compose.yml created"

# 2. nginx.conf.template
cat > nginx.conf.template << 'NGINX_TEMPLATE_EOF'
events {
    worker_connections 1024;
}

http {
    # Upstream configuration with primary/backup pattern
    upstream app_backend {
        # Active pool: ${ACTIVE_POOL}
        
        # Primary server (active pool)
        server ${PRIMARY_HOST}:${PRIMARY_PORT} max_fails=1 fail_timeout=5s;
        
        # Backup server (standby pool)
        server ${BACKUP_HOST}:${BACKUP_PORT} backup;
    }

    # Logging
    access_log /var/log/nginx/access.log;
    error_log /var/log/nginx/error.log;

    server {
        listen 80;
        server_name localhost;

        # Proxy timeouts - detect failures quickly
        proxy_connect_timeout 2s;
        proxy_send_timeout 3s;
        proxy_read_timeout 3s;

        # Retry configuration
        proxy_next_upstream error timeout http_500 http_502 http_503 http_504;
        proxy_next_upstream_tries 2;
        proxy_next_upstream_timeout 10s;

        location / {
            proxy_pass http://app_backend;
            
            # Preserve original headers
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto $scheme;

            # Don't buffer - faster failover detection
            proxy_buffering off;
            
            # Keep connections alive
            proxy_http_version 1.1;
            proxy_set_header Connection "";
        }

        # Health check endpoint
        location /nginx-health {
            access_log off;
            return 200 "nginx healthy\n";
            add_header Content-Type text/plain;
        }
    }
}
NGINX_TEMPLATE_EOF

echo "✓ nginx.conf.template created"

# 3. .env.example
cat > .env.example << 'ENV_EXAMPLE_EOF'
# Blue/Green Deployment Configuration

# Container Images - Docker Hub references
# Note: Both blue and green use the same image
# Differentiation happens via APP_POOL environment variable
BLUE_IMAGE=yimikaade/wonderful:devops-stage-two
GREEN_IMAGE=yimikaade/wonderful:devops-stage-two

# Active Pool Configuration (blue or green)
ACTIVE_POOL=blue

# Release Identifiers
RELEASE_ID_BLUE=blue-v1.0.0
RELEASE_ID_GREEN=green-v1.0.0

# Application Port (default: 3000)
PORT=3000
ENV_EXAMPLE_EOF

echo "✓ .env.example created"

# 4. setup.sh
cat > setup.sh << 'SETUP_EOF'
#!/bin/bash

set -e

# Load environment variables
if [ ! -f .env ]; then
    echo "Error: .env file not found. Copy .env.example to .env and configure it."
    exit 1
fi

source .env

# Determine primary and backup based on ACTIVE_POOL
if [ "$ACTIVE_POOL" = "blue" ]; then
    PRIMARY_HOST="blue_app"
    PRIMARY_PORT="${PORT:-3000}"
    BACKUP_HOST="green_app"
    BACKUP_PORT="${PORT:-3000}"
elif [ "$ACTIVE_POOL" = "green" ]; then
    PRIMARY_HOST="green_app"
    PRIMARY_PORT="${PORT:-3000}"
    BACKUP_HOST="blue_app"
    BACKUP_PORT="${PORT:-3000}"
else
    echo "Error: ACTIVE_POOL must be either 'blue' or 'green'"
    exit 1
fi

echo "Configuring nginx with:"
echo "  Active Pool: $ACTIVE_POOL"
echo "  Primary: $PRIMARY_HOST:$PRIMARY_PORT"
echo "  Backup: $BACKUP_HOST:$BACKUP_PORT"

# Generate nginx config from template
export PRIMARY_HOST PRIMARY_PORT BACKUP_HOST BACKUP_PORT ACTIVE_POOL
envsubst '${PRIMARY_HOST} ${PRIMARY_PORT} ${BACKUP_HOST} ${BACKUP_PORT} ${ACTIVE_POOL}' \
    < nginx.conf.template > nginx.conf

echo "Nginx configuration generated successfully."
SETUP_EOF

chmod +x setup.sh
echo "✓ setup.sh created"

# 5. deploy.sh
cat > deploy.sh << 'DEPLOY_EOF'
#!/bin/bash

set -e

echo "=== Blue/Green Deployment Script ==="
echo ""

# Step 1: Setup nginx configuration
echo "Step 1: Generating nginx configuration..."
bash setup.sh
echo ""

# Step 2: Start services
echo "Step 2: Starting Docker Compose services..."
docker-compose down 2>/dev/null || true
docker-compose up -d
echo ""

# Step 3: Wait for services to be healthy
echo "Step 3: Waiting for services to be ready..."
sleep 5

# Check if services are running
if ! docker-compose ps | grep -q "Up"; then
    echo "Error: Services failed to start"
    docker-compose logs
    exit 1
fi

echo "Services started successfully!"
echo ""

# Step 4: Test the deployment
echo "Step 4: Testing deployment..."
echo ""

# Test nginx endpoint
echo "Testing nginx endpoint (http://localhost:8080/version)..."
response=$(curl -s -w "\nHTTP_CODE:%{http_code}" http://localhost:8080/version)
http_code=$(echo "$response" | grep "HTTP_CODE" | cut -d':' -f2)

if [ "$http_code" = "200" ]; then
    echo "✓ Nginx endpoint is healthy (HTTP $http_code)"
    echo "$response" | grep -v "HTTP_CODE" | head -10
else
    echo "✗ Nginx endpoint returned HTTP $http_code"
    exit 1
fi

echo ""
echo "=== Deployment Complete ==="
echo "Nginx proxy: http://localhost:8080"
echo "Blue direct: http://localhost:8081"
echo "Green direct: http://localhost:8082"
echo ""
echo "Use 'docker-compose logs -f' to view logs"
DEPLOY_EOF

chmod +x deploy.sh
echo "✓ deploy.sh created"

# 6. test-failover.sh
cat > test-failover.sh << 'TEST_FAILOVER_EOF'
#!/bin/bash

set -e

source .env

echo "=== Blue/Green Failover Test ==="
echo ""

# Function to extract headers
extract_header() {
    local header_name=$1
    local response=$2
    echo "$response" | grep -i "^$header_name:" | cut -d' ' -f2- | tr -d '\r'
}

# Function to test endpoint
test_endpoint() {
    local url=$1
    local expected_pool=$2
    local expected_release=$3
    
    echo "Testing $url..."
    response=$(curl -s -i "$url")
    http_code=$(echo "$response" | grep "^HTTP" | awk '{print $2}')
    app_pool=$(extract_header "X-App-Pool" "$response")
    release_id=$(extract_header "X-Release-Id" "$response")
    
    echo "  HTTP Code: $http_code"
    echo "  X-App-Pool: $app_pool"
    echo "  X-Release-Id: $release_id"
    
    if [ "$http_code" != "200" ]; then
        echo "  ✗ FAIL: Expected HTTP 200, got $http_code"
        return 1
    fi
    
    if [ "$expected_pool" != "" ] && [ "$app_pool" != "$expected_pool" ]; then
        echo "  ✗ FAIL: Expected pool $expected_pool, got $app_pool"
        return 1
    fi
    
    if [ "$expected_release" != "" ] && [ "$release_id" != "$expected_release" ]; then
        echo "  ✗ FAIL: Expected release $expected_release, got $release_id"
        return 1
    fi
    
    echo "  ✓ PASS"
    echo ""
    return 0
}

# Test 1: Baseline - Active pool (should be blue by default)
echo "Test 1: Baseline Test"
if [ "$ACTIVE_POOL" = "blue" ]; then
    test_endpoint "http://localhost:8080/version" "blue" "$RELEASE_ID_BLUE"
else
    test_endpoint "http://localhost:8080/version" "green" "$RELEASE_ID_GREEN"
fi

# Test 2: Induce chaos on active pool
echo "Test 2: Inducing Chaos on $ACTIVE_POOL..."
if [ "$ACTIVE_POOL" = "blue" ]; then
    chaos_url="http://localhost:8081/chaos/start?mode=error"
    backup_pool="green"
    backup_release="$RELEASE_ID_GREEN"
else
    chaos_url="http://localhost:8082/chaos/start?mode=error"
    backup_pool="blue"
    backup_release="$RELEASE_ID_BLUE"
fi

echo "  Triggering chaos at $chaos_url..."
curl -s -X POST "$chaos_url" > /dev/null
echo "  Chaos triggered successfully"
echo ""

# Wait a moment for nginx to detect the failure
sleep 2

# Test 3: Verify automatic failover to backup pool
echo "Test 3: Verify Failover to Backup Pool ($backup_pool)"
test_endpoint "http://localhost:8080/version" "$backup_pool" "$backup_release"

# Test 4: Stability test - make multiple requests
echo "Test 4: Stability Test (10 consecutive requests)"
success_count=0
backup_count=0
fail_count=0

for i in {1..10}; do
    response=$(curl -s -i http://localhost:8080/version)
    http_code=$(echo "$response" | grep "^HTTP" | awk '{print $2}')
    app_pool=$(extract_header "X-App-Pool" "$response")
    
    if [ "$http_code" = "200" ]; then
        success_count=$((success_count + 1))
        if [ "$app_pool" = "$backup_pool" ]; then
            backup_count=$((backup_count + 1))
        fi
        echo "  Request $i: ✓ HTTP $http_code from $app_pool"
    else
        fail_count=$((fail_count + 1))
        echo "  Request $i: ✗ HTTP $http_code"
    fi
done

echo ""
echo "Results:"
echo "  Total requests: 10"
echo "  Successful (200): $success_count"
echo "  From backup pool ($backup_pool): $backup_count"
echo "  Failed: $fail_count"
echo ""

# Evaluate results
if [ $fail_count -gt 0 ]; then
    echo "✗ FAIL: Found $fail_count non-200 responses"
    exit 1
fi

backup_percentage=$((backup_count * 100 / 10))
if [ $backup_percentage -lt 95 ]; then
    echo "✗ FAIL: Only $backup_percentage% from backup pool (need ≥95%)"
    exit 1
fi

echo "✓ PASS: All tests passed!"
echo "  - 0 failed requests"
echo "  - $backup_percentage% from backup pool (≥95% required)"

# Test 5: Stop chaos and verify
echo ""
echo "Test 5: Stopping Chaos"
if [ "$ACTIVE_POOL" = "blue" ]; then
    stop_url="http://localhost:8081/chaos/stop"
else
    stop_url="http://localhost:8082/chaos/stop"
fi

curl -s -X POST "$stop_url" > /dev/null
echo "  Chaos stopped"

echo ""
echo "=== All Failover Tests Passed ==="
TEST_FAILOVER_EOF

chmod +x test-failover.sh
echo "✓ test-failover.sh created"

# 7. .gitignore
cat > .gitignore << 'GITIGNORE_EOF'
# Environment
.env
.env.local

# Generated nginx config
nginx.conf

# Backup files
*.bak

# Logs
*.log

# Docker
.docker/

# OS
.DS_Store
Thumbs.db

# IDE
.vscode/
.idea/
*.swp
*.swo
*~
GITIGNORE_EOF

echo "✓ .gitignore created"

# 8. Create quick-deploy.sh
cat > quick-deploy.sh << 'QUICK_DEPLOY_EOF'
#!/bin/bash

set -e

echo "========================================="
echo "  Blue/Green Quick Deploy"
echo "========================================="
echo ""

# Create .env with the correct image
echo "Creating .env file..."
cat > .env << 'EOF'
BLUE_IMAGE=yimikaade/wonderful:devops-stage-two
GREEN_IMAGE=yimikaade/wonderful:devops-stage-two
ACTIVE_POOL=blue
RELEASE_ID_BLUE=blue-v1.0.0
RELEASE_ID_GREEN=green-v1.0.0
PORT=3000
EOF

echo "✓ .env file created"
echo ""

# Make all scripts executable
echo "Making scripts executable..."
chmod +x *.sh 2>/dev/null || true
echo "✓ Scripts are executable"
echo ""

# Pull the image
echo "Pulling Docker image: yimikaade/wonderful:devops-stage-two"
docker pull yimikaade/wonderful:devops-stage-two
echo "✓ Image pulled successfully"
echo ""

# Deploy
echo "Deploying services..."
./deploy.sh

echo ""
echo "========================================="
echo "  Deployment Complete!"
echo "========================================="
echo ""
echo "Your services are running at:"
echo "  Nginx (main):  http://localhost:8080"
echo "  Blue (direct): http://localhost:8081"
echo "  Green (direct): http://localhost:8082"
echo ""
echo "Next steps:"
echo "  1. Test: curl http://localhost:8080/version"
echo "  2. Test failover: ./test-failover.sh"
echo ""
echo "========================================="
QUICK_DEPLOY_EOF

chmod +x quick-deploy.sh
echo "✓ quick-deploy.sh created"

# 9. Create README.md
cat > README.md << 'README_EOF'
# Blue/Green Deployment with Nginx

Zero-downtime blue/green deployment using nginx and Docker Compose.

## Quick Start

```bash
# Create all files
bash create-all-files.sh

# Deploy
chmod +x quick-deploy.sh
./quick-deploy.sh

# Test
./test-failover.sh
```

## Configuration

Edit `.env` with your Docker Hub images:

```bash
BLUE_IMAGE=yimikaade/wonderful:devops-stage-two
GREEN_IMAGE=yimikaade/wonderful:devops-stage-two
ACTIVE_POOL=blue
RELEASE_ID_BLUE=blue-v1.0.0
RELEASE_ID_GREEN=green-v1.0.0
PORT=3000
```

## Endpoints

- **Nginx**: http://localhost:8080
- **Blue**: http://localhost:8081  
- **Green**: http://localhost:8082

## Testing Failover

```bash
# Trigger chaos on blue
curl -X POST http://localhost:8081/chaos/start?mode=error

# Verify failover to green
curl http://localhost:8080/version

# Stop chaos
curl -X POST http://localhost:8081/chaos/stop
```

## Commands

```bash
./deploy.sh          # Deploy everything
./test-failover.sh   # Test automatic failover
docker-compose logs  # View logs
docker-compose down  # Stop services
```

## Architecture

- Primary/backup upstream pattern
- Fast failure detection (2-3s timeouts)
- Automatic retry on error/timeout/5xx
- Headers forwarded unchanged
- Zero client-facing failures

## Requirements

- Docker & Docker Compose
- Ports 8080, 8081, 8082 available
- Image: `yimikaade/wonderful:devops-stage-two`
README_EOF

echo "✓ README.md created"

echo ""
echo "========================================="
echo "  ALL FILES CREATED SUCCESSFULLY!"
echo "========================================="
echo ""
echo "Files created:"
echo "  1. docker-compose.yml"
echo "  2. nginx.conf.template"
echo "  3. .env.example"
echo "  4. setup.sh"
echo "  5. deploy.sh"
echo "  6. test-failover.sh"
echo "  7. .gitignore"
echo "  8. quick-deploy.sh"
echo "  9. README.md"
echo ""
echo "Next steps:"
echo "  1. Run: chmod +x quick-deploy.sh"
echo "  2. Run: ./quick-deploy.sh"
echo "  3. Test: ./test-failover.sh"
echo ""
echo "========================================="
