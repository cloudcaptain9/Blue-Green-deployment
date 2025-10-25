#!/bin/bash

echo "=== Blue/Green Deployment Troubleshooting ==="
echo ""

# Function to check command
check_command() {
    if command -v $1 &> /dev/null; then
        echo "✓ $1 is installed"
        return 0
    else
        echo "✗ $1 is NOT installed"
        return 1
    fi
}

# Check prerequisites
echo "1. Checking Prerequisites..."
check_command docker
check_command docker-compose
check_command curl
check_command envsubst

echo ""
echo "2. Checking Port Availability..."
for port in 8080 8081 8082; do
    if lsof -i :$port > /dev/null 2>&1 || netstat -tuln 2>/dev/null | grep -q ":$port "; then
        echo "⚠ Port $port is in use"
        echo "  Process using port:"
        lsof -i :$port 2>/dev/null || netstat -tulpn 2>/dev/null | grep ":$port " || echo "  (unable to determine)"
    else
        echo "✓ Port $port is available"
    fi
done

echo ""
echo "3. Checking Docker Status..."
if docker info > /dev/null 2>&1; then
    echo "✓ Docker daemon is running"
else
    echo "✗ Docker daemon is NOT running"
    echo "  Start Docker and try again"
    exit 1
fi

echo ""
echo "4. Checking Environment Configuration..."
if [ -f .env ]; then
    echo "✓ .env file exists"
    source .env
    
    # Validate required variables
    errors=0
    for var in BLUE_IMAGE GREEN_IMAGE ACTIVE_POOL RELEASE_ID_BLUE RELEASE_ID_GREEN; do
        if [ -z "${!var}" ]; then
            echo "✗ $var is not set in .env"
            errors=$((errors + 1))
        else
            echo "✓ $var is set: ${!var}"
        fi
    done
    
    # Validate ACTIVE_POOL value
    if [ "$ACTIVE_POOL" != "blue" ] && [ "$ACTIVE_POOL" != "green" ]; then
        echo "✗ ACTIVE_POOL must be 'blue' or 'green', got: $ACTIVE_POOL"
        errors=$((errors + 1))
    fi
    
    if [ $errors -gt 0 ]; then
        echo ""
        echo "Found $errors configuration error(s). Please fix .env file."
        exit 1
    fi
else
    echo "✗ .env file not found"
    echo "  Copy .env.example to .env and configure it"
    exit 1
fi

echo ""
echo "5. Checking Container Status..."
if docker-compose ps > /dev/null 2>&1; then
    docker-compose ps
    
    # Check if services are running
    running=$(docker-compose ps --services --filter "status=running" | wc -l)
    total=$(docker-compose ps --services | wc -l)
    
    if [ "$running" -eq "$total" ]; then
        echo "✓ All $total services are running"
    else
        echo "⚠ Only $running of $total services are running"
    fi
else
    echo "⚠ No containers found (may not be deployed yet)"
fi

echo ""
echo "6. Checking Container Health..."
for service in blue_app green_app; do
    if docker-compose ps $service 2>/dev/null | grep -q "Up"; then
        health=$(docker inspect --format='{{.State.Health.Status}}' ${service} 2>/dev/null || echo "unknown")
        echo "$service: $health"
    else
        echo "$service: not running"
    fi
done

echo ""
echo "7. Testing Direct Container Access..."
for port in 8081 8082; do
    app_name=$([ "$port" = "8081" ] && echo "blue" || echo "green")
    echo -n "Testing $app_name on port $port: "
    
    if response=$(curl -s -m 5 -w "%{http_code}" http://localhost:$port/healthz -o /dev/null 2>&1); then
        echo "HTTP $response"
    else
        echo "Connection failed"
        echo "  Check if container is running: docker-compose ps ${app_name}_app"
        echo "  Check logs: docker-compose logs ${app_name}_app"
    fi
done

echo ""
echo "8. Testing Nginx Proxy..."
if curl -s -m 5 http://localhost:8080/version > /dev/null 2>&1; then
    echo "✓ Nginx proxy is responding"
    
    # Check headers
    echo ""
    echo "Response headers:"
    curl -s -i http://localhost:8080/version | grep -E "^(HTTP|X-App-Pool|X-Release-Id)" | head -10
else
    echo "✗ Nginx proxy is not responding"
    echo "  Check if nginx container is running: docker-compose ps nginx"
    echo "  Check nginx logs: docker-compose logs nginx"
    echo "  Check nginx config: docker-compose exec nginx cat /etc/nginx/nginx.conf"
fi

echo ""
echo "9. Checking Nginx Configuration..."
if [ -f nginx.conf ]; then
    echo "✓ nginx.conf exists"
    
    # Validate nginx config syntax
    if docker-compose exec -T nginx nginx -t > /dev/null 2>&1; then
        echo "✓ nginx.conf syntax is valid"
    else
        echo "✗ nginx.conf has syntax errors"
        docker-compose exec nginx nginx -t
    fi
    
    # Show upstream configuration
    echo ""
    echo "Upstream configuration:"
    grep -A 10 "upstream app_backend" nginx.conf
else
    echo "✗ nginx.conf not found"
    echo "  Run: ./setup.sh"
fi

echo ""
echo "10. Recent Container Logs (last 20 lines)..."
echo ""
echo "--- Nginx Logs ---"
docker-compose logs --tail=20 nginx 2>/dev/null || echo "No logs available"

echo ""
echo "--- Blue App Logs ---"
docker-compose logs --tail=20 blue_app 2>/dev/null || echo "No logs available"

echo ""
echo "--- Green App Logs ---"
docker-compose logs --tail=20 green_app 2>/dev/null || echo "No logs available"

echo ""
echo "=== Troubleshooting Complete ==="
echo ""
echo "Common Solutions:"
echo "  - Services not starting: docker-compose down && docker-compose up -d"
echo "  - Port conflicts: Stop other services using ports 8080-8082"
echo "  - Config errors: Run ./setup.sh to regenerate nginx.conf"
echo "  - Image not found: Verify BLUE_IMAGE and GREEN_IMAGE in .env"
echo "  - Failover not working: Check timeouts and max_fails in nginx.conf"
echo ""
echo "For more help, see README.md"
