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
