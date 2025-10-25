#!/bin/bash

# Quick verification script to check deployment status

set -e

echo "=== Deployment Verification ==="
echo ""

# Check if .env exists
if [ ! -f .env ]; then
    echo "✗ .env file not found"
    echo "  Run: cp .env.example .env"
    exit 1
else
    echo "✓ .env file exists"
fi

# Check if nginx.conf was generated
if [ ! -f nginx.conf ]; then
    echo "✗ nginx.conf not generated"
    echo "  Run: ./setup.sh"
    exit 1
else
    echo "✓ nginx.conf generated"
fi

# Check if docker-compose is running
if ! docker-compose ps | grep -q "Up"; then
    echo "✗ Services are not running"
    echo "  Run: ./deploy.sh"
    exit 1
else
    echo "✓ Services are running"
fi

echo ""
echo "=== Service Status ==="
docker-compose ps

echo ""
echo "=== Testing Endpoints ==="
echo ""

# Test nginx endpoint
echo -n "Nginx (8080): "
if response=$(curl -s -w "%{http_code}" http://localhost:8080/version -o /dev/null); then
    if [ "$response" = "200" ]; then
        echo "✓ HTTP $response"
    else
        echo "✗ HTTP $response"
    fi
else
    echo "✗ Connection failed"
fi

# Test blue endpoint
echo -n "Blue (8081):  "
if response=$(curl -s -w "%{http_code}" http://localhost:8081/version -o /dev/null); then
    if [ "$response" = "200" ]; then
        echo "✓ HTTP $response"
    else
        echo "⚠ HTTP $response (may be in chaos mode)"
    fi
else
    echo "✗ Connection failed"
fi

# Test green endpoint
echo -n "Green (8082): "
if response=$(curl -s -w "%{http_code}" http://localhost:8082/version -o /dev/null); then
    if [ "$response" = "200" ]; then
        echo "✓ HTTP $response"
    else
        echo "⚠ HTTP $response (may be in chaos mode)"
    fi
else
    echo "✗ Connection failed"
fi

echo ""
echo "=== Active Configuration ==="
source .env
echo "Active Pool: $ACTIVE_POOL"
echo "Blue Image: $BLUE_IMAGE"
echo "Green Image: $GREEN_IMAGE"
echo "Blue Release: $RELEASE_ID_BLUE"
echo "Green Release: $RELEASE_ID_GREEN"

echo ""
echo "=== Current Active Pool Headers ==="
curl -s -i http://localhost:8080/version | grep -E "^(HTTP|X-App-Pool|X-Release-Id)"

echo ""
echo ""
echo "=== Verification Complete ==="
echo "To run failover tests: ./test-failover.sh"
echo "To view logs: docker-compose logs -f"
echo "To stop services: docker-compose down"
