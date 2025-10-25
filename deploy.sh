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
