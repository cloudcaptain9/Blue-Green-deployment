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
