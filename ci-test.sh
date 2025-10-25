#!/bin/bash

# CI/Grader-compatible test script
# Validates all requirements for blue/green deployment

set -e

PASSED=0
FAILED=0

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

log_pass() {
    echo -e "${GREEN}✓ PASS${NC}: $1"
    PASSED=$((PASSED + 1))
}

log_fail() {
    echo -e "${RED}✗ FAIL${NC}: $1"
    FAILED=$((FAILED + 1))
}

log_info() {
    echo -e "${YELLOW}ℹ INFO${NC}: $1"
}

echo "========================================"
echo "  Blue/Green Deployment CI Test Suite  "
echo "========================================"
echo ""

# Load environment
if [ ! -f .env ]; then
    log_fail ".env file not found"
    exit 1
fi

source .env

# Test 1: Environment validation
echo "Test 1: Environment Validation"
echo "--------------------------------"

if [ -n "$BLUE_IMAGE" ]; then
    log_pass "BLUE_IMAGE is set: $BLUE_IMAGE"
else
    log_fail "BLUE_IMAGE is not set"
fi

if [ -n "$GREEN_IMAGE" ]; then
    log_pass "GREEN_IMAGE is set: $GREEN_IMAGE"
else
    log_fail "GREEN_IMAGE is not set"
fi

if [ "$ACTIVE_POOL" = "blue" ] || [ "$ACTIVE_POOL" = "green" ]; then
    log_pass "ACTIVE_POOL is valid: $ACTIVE_POOL"
else
    log_fail "ACTIVE_POOL must be 'blue' or 'green', got: $ACTIVE_POOL"
fi

if [ -n "$RELEASE_ID_BLUE" ]; then
    log_pass "RELEASE_ID_BLUE is set: $RELEASE_ID_BLUE"
else
    log_fail "RELEASE_ID_BLUE is not set"
fi

if [ -n "$RELEASE_ID_GREEN" ]; then
    log_pass "RELEASE_ID_GREEN is set: $RELEASE_ID_GREEN"
else
    log_fail "RELEASE_ID_GREEN is not set"
fi

echo ""

# Test 2: File structure
echo "Test 2: Required Files"
echo "----------------------"

for file in docker-compose.yml nginx.conf.template setup.sh deploy.sh test-failover.sh README.md .env.example; do
    if [ -f "$file" ]; then
        log_pass "$file exists"
    else
        log_fail "$file is missing"
    fi
done

echo ""

# Test 3: Service availability
echo "Test 3: Service Availability"
echo "----------------------------"

# Check if services are running
if docker-compose ps | grep -q "Up"; then
    log_pass "Docker Compose services are running"
else
    log_fail "Docker Compose services are not running"
    echo "Attempting to start services..."
    ./deploy.sh > /dev/null 2>&1 || log_fail "Failed to start services"
fi

# Wait for services to be ready
sleep 3

echo ""

# Test 4: Endpoint accessibility
echo "Test 4: Endpoint Accessibility"
echo "-------------------------------"

# Test nginx
if response=$(curl -s -w "%{http_code}" http://localhost:8080/version -o /dev/null 2>&1); then
    if [ "$response" = "200" ]; then
        log_pass "Nginx endpoint (8080) returns 200"
    else
        log_fail "Nginx endpoint (8080) returns $response"
    fi
else
    log_fail "Cannot connect to nginx endpoint (8080)"
fi

# Test blue
if response=$(curl -s -w "%{http_code}" http://localhost:8081/version -o /dev/null 2>&1); then
    if [ "$response" = "200" ]; then
        log_pass "Blue endpoint (8081) returns 200"
    else
        log_info "Blue endpoint (8081) returns $response (may be in chaos)"
    fi
else
    log_fail "Cannot connect to blue endpoint (8081)"
fi

# Test green
if response=$(curl -s -w "%{http_code}" http://localhost:8082/version -o /dev/null 2>&1); then
    if [ "$response" = "200" ]; then
        log_pass "Green endpoint (8082) returns 200"
    else
        log_info "Green endpoint (8082) returns $response (may be in chaos)"
    fi
else
    log_fail "Cannot connect to green endpoint (8082)"
fi

echo ""

# Test 5: Baseline headers
echo "Test 5: Baseline Headers"
echo "------------------------"

response=$(curl -s -i http://localhost:8080/version)
app_pool=$(echo "$response" | grep -i "^X-App-Pool:" | cut -d' ' -f2- | tr -d '\r')
release_id=$(echo "$response" | grep -i "^X-Release-Id:" | cut -d' ' -f2- | tr -d '\r')

if [ "$ACTIVE_POOL" = "blue" ]; then
    expected_release="$RELEASE_ID_BLUE"
else
    expected_release="$RELEASE_ID_GREEN"
fi

if [ "$app_pool" = "$ACTIVE_POOL" ]; then
    log_pass "X-App-Pool header matches active pool: $app_pool"
else
    log_fail "X-App-Pool is '$app_pool', expected '$ACTIVE_POOL'"
fi

if [ "$release_id" = "$expected_release" ]; then
    log_pass "X-Release-Id header matches: $release_id"
else
    log_fail "X-Release-Id is '$release_id', expected '$expected_release'"
fi

echo ""

# Test 6: Chaos and failover
echo "Test 6: Chaos and Failover"
echo "--------------------------"

# Determine chaos URL and backup pool
if [ "$ACTIVE_POOL" = "blue" ]; then
    chaos_port="8081"
    backup_pool="green"
    backup_release="$RELEASE_ID_GREEN"
else
    chaos_port="8082"
    backup_pool="blue"
    backup_release="$RELEASE_ID_BLUE"
fi

# Trigger chaos
log_info "Triggering chaos on $ACTIVE_POOL (port $chaos_port)"
curl -s -X POST "http://localhost:$chaos_port/chaos/start?mode=error" > /dev/null 2>&1

# Wait for nginx to detect failure
sleep 2

# Test failover
failover_response=$(curl -s -i http://localhost:8080/version)
failover_code=$(echo "$failover_response" | grep "^HTTP" | awk '{print $2}')
failover_pool=$(echo "$failover_response" | grep -i "^X-App-Pool:" | cut -d' ' -f2- | tr -d '\r')
failover_release=$(echo "$failover_response" | grep -i "^X-Release-Id:" | cut -d' ' -f2- | tr -d '\r')

if [ "$failover_code" = "200" ]; then
    log_pass "Request after chaos returns 200"
else
    log_fail "Request after chaos returns $failover_code (expected 200)"
fi

if [ "$failover_pool" = "$backup_pool" ]; then
    log_pass "Traffic failed over to backup pool: $failover_pool"
else
    log_fail "Traffic did not fail over. Pool: $failover_pool, expected: $backup_pool"
fi

if [ "$failover_release" = "$backup_release" ]; then
    log_pass "X-Release-Id matches backup pool: $failover_release"
else
    log_fail "X-Release-Id is '$failover_release', expected '$backup_release'"
fi

echo ""

# Test 7: Stability test
echo "Test 7: Stability Test (10 requests)"
echo "-------------------------------------"

success_count=0
backup_count=0
non_200_count=0

for i in {1..10}; do
    test_response=$(curl -s -i http://localhost:8080/version)
    test_code=$(echo "$test_response" | grep "^HTTP" | awk '{print $2}')
    test_pool=$(echo "$test_response" | grep -i "^X-App-Pool:" | cut -d' ' -f2- | tr -d '\r')
    
    if [ "$test_code" = "200" ]; then
        success_count=$((success_count + 1))
        if [ "$test_pool" = "$backup_pool" ]; then
            backup_count=$((backup_count + 1))
        fi
    else
        non_200_count=$((non_200_count + 1))
    fi
done

if [ $non_200_count -eq 0 ]; then
    log_pass "All 10 requests returned 200 (0 failures)"
else
    log_fail "$non_200_count requests returned non-200 status"
fi

backup_percentage=$((backup_count * 100 / 10))
if [ $backup_percentage -ge 95 ]; then
    log_pass "$backup_percentage% of requests from backup pool (≥95% required)"
else
    log_fail "Only $backup_percentage% from backup pool (need ≥95%)"
fi

# Stop chaos
log_info "Stopping chaos on port $chaos_port"
curl -s -X POST "http://localhost:$chaos_port/chaos/stop" > /dev/null 2>&1

echo ""

# Test 8: Nginx configuration validation
echo "Test 8: Nginx Configuration"
echo "---------------------------"

if [ -f nginx.conf ]; then
    log_pass "nginx.conf file exists"
    
    # Check for required directives
    if grep -q "max_fails" nginx.conf; then
        log_pass "nginx.conf contains max_fails directive"
    else
        log_fail "nginx.conf missing max_fails directive"
    fi
    
    if grep -q "backup" nginx.conf; then
        log_pass "nginx.conf contains backup directive"
    else
        log_fail "nginx.conf missing backup directive"
    fi
    
    if grep -q "proxy_next_upstream" nginx.conf; then
        log_pass "nginx.conf contains proxy_next_upstream directive"
    else
        log_fail "nginx.conf missing proxy_next_upstream directive"
    fi
    
    if grep -q "fail_timeout" nginx.conf; then
        log_pass "nginx.conf contains fail_timeout directive"
    else
        log_fail "nginx.conf missing fail_timeout directive"
    fi
else
    log_fail "nginx.conf file not found"
fi

echo ""

# Summary
echo "========================================"
echo "             Test Summary               "
echo "========================================"
echo -e "${GREEN}Passed: $PASSED${NC}"
echo -e "${RED}Failed: $FAILED${NC}"
echo "========================================"

if [ $FAILED -eq 0 ]; then
    echo -e "${GREEN}All tests passed! ✓${NC}"
    exit 0
else
    echo -e "${RED}Some tests failed. Please review the output above.${NC}"
    exit 1
fi
