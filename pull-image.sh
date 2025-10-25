#!/bin/bash

# Script to pull and verify Docker Hub images

set -e

echo "=== Docker Hub Image Puller ==="
echo ""

# Check if .env exists
if [ ! -f .env ]; then
    echo "Error: .env file not found"
    echo "Please create .env from .env.example and configure your image references"
    exit 1
fi

# Load environment
source .env

# Validate required variables
if [ -z "$BLUE_IMAGE" ] || [ -z "$GREEN_IMAGE" ]; then
    echo "Error: BLUE_IMAGE and GREEN_IMAGE must be set in .env"
    exit 1
fi

echo "Configuration:"
echo "  Blue Image:  $BLUE_IMAGE"
echo "  Green Image: $GREEN_IMAGE"
echo ""

# Check if Docker is running
if ! docker info > /dev/null 2>&1; then
    echo "Error: Docker daemon is not running"
    exit 1
fi

# Function to pull and verify image
pull_and_verify() {
    local image=$1
    local color=$2
    
    echo "----------------------------------------"
    echo "Pulling $color image: $image"
    echo "----------------------------------------"
    
    # Pull the image
    if docker pull "$image"; then
        echo "✓ Successfully pulled $image"
        
        # Get image details
        echo ""
        echo "$color Image Details:"
        docker images "$image" --format "table {{.Repository}}\t{{.Tag}}\t{{.Size}}\t{{.CreatedAt}}"
        
        # Try to get image labels (if any)
        echo ""
        echo "$color Image Metadata:"
        docker inspect "$image" --format='{{json .Config.Labels}}' 2>/dev/null | \
            python3 -m json.tool 2>/dev/null || echo "  No labels found"
        
        return 0
    else
        echo "✗ Failed to pull $image"
        echo ""
        echo "Possible reasons:"
        echo "  1. Image does not exist on Docker Hub"
        echo "  2. Image name or tag is incorrect"
        echo "  3. Image is private and requires authentication"
        echo "  4. Network connectivity issues"
        echo ""
        echo "Troubleshooting:"
        echo "  - Verify image name: $image"
        echo "  - Check if you need to login: docker login"
        echo "  - Test manually: docker pull $image"
        return 1
    fi
}

# Pull blue image
if ! pull_and_verify "$BLUE_IMAGE" "Blue"; then
    echo ""
    echo "=== Blue Image Pull Failed ==="
    exit 1
fi

echo ""

# Pull green image
if ! pull_and_verify "$GREEN_IMAGE" "Green"; then
    echo ""
    echo "=== Green Image Pull Failed ==="
    exit 1
fi

echo ""
echo "========================================"
echo "  ✓ All Images Pulled Successfully"
echo "========================================"
echo ""

# Optional: Test if images respond to expected endpoints
echo "Do you want to test if the images have the required endpoints? (y/N)"
read -r test_endpoints

if [ "$test_endpoints" = "y" ] || [ "$test_endpoints" = "Y" ]; then
    echo ""
    echo "Testing Blue Image Endpoints..."
    echo "Starting temporary blue container..."
    
    # Start blue container temporarily
    docker run -d --rm --name test_blue \
        -p 9001:${PORT:-3000} \
        -e APP_POOL=blue \
        -e RELEASE_ID=test-blue \
        -e PORT=${PORT:-3000} \
        "$BLUE_IMAGE" > /dev/null 2>&1
    
    sleep 3
    
    # Test endpoints
    echo "  Testing /version endpoint..."
    if curl -s -f http://localhost:9001/version > /dev/null 2>&1; then
        echo "    ✓ /version responds"
        response=$(curl -s -i http://localhost:9001/version)
        pool=$(echo "$response" | grep -i "X-App-Pool:" | cut -d' ' -f2- | tr -d '\r')
        echo "    X-App-Pool: $pool"
    else
        echo "    ✗ /version does not respond"
    fi
    
    echo "  Testing /healthz endpoint..."
    if curl -s -f http://localhost:9001/healthz > /dev/null 2>&1; then
        echo "    ✓ /healthz responds"
    else
        echo "    ✗ /healthz does not respond"
    fi
    
    # Stop test container
    docker stop test_blue > /dev/null 2>&1
    
    echo ""
    echo "Testing Green Image Endpoints..."
    echo "Starting temporary green container..."
    
    # Start green container temporarily
    docker run -d --rm --name test_green \
        -p 9002:${PORT:-3000} \
        -e APP_POOL=green \
        -e RELEASE_ID=test-green \
        -e PORT=${PORT:-3000} \
        "$GREEN_IMAGE" > /dev/null 2>&1
    
    sleep 3
    
    # Test endpoints
    echo "  Testing /version endpoint..."
    if curl -s -f http://localhost:9002/version > /dev/null 2>&1; then
        echo "    ✓ /version responds"
        response=$(curl -s -i http://localhost:9002/version)
        pool=$(echo "$response" | grep -i "X-App-Pool:" | cut -d' ' -f2- | tr -d '\r')
        echo "    X-App-Pool: $pool"
    else
        echo "    ✗ /version does not respond"
    fi
    
    echo "  Testing /healthz endpoint..."
    if curl -s -f http://localhost:9002/healthz > /dev/null 2>&1; then
        echo "    ✓ /healthz responds"
    else
        echo "    ✗ /healthz does not respond"
    fi
    
    # Stop test container
    docker stop test_green > /dev/null 2>&1
    
    echo ""
fi

echo "========================================"
echo "Images are ready for deployment!"
echo ""
echo "Next steps:"
echo "  1. Run: ./deploy.sh"
echo "  2. Test: ./test-failover.sh"
echo "========================================"
