#!/bin/bash

# Blue/Green Helper Script - Interactive menu for common operations

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

show_header() {
    clear
    echo -e "${BLUE}╔════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║    Blue/Green Deployment Helper           ║${NC}"
    echo -e "${BLUE}╔════════════════════════════════════════════╗${NC}"
    echo ""
}

show_menu() {
    echo "Select an operation:"
    echo ""
    echo "  ${GREEN}1${NC}) Deploy services"
    echo "  ${GREEN}2${NC}) Verify deployment"
    echo "  ${GREEN}3${NC}) Test failover"
    echo "  ${GREEN}4${NC}) View status"
    echo "  ${GREEN}5${NC}) View logs"
    echo "  ${GREEN}6${NC}) Trigger chaos"
    echo "  ${GREEN}7${NC}) Stop chaos"
    echo "  ${GREEN}8${NC}) Switch active pool"
    echo "  ${GREEN}9${NC}) Restart services"
    echo "  ${GREEN}10${NC}) Stop services"
    echo "  ${GREEN}11${NC}) Troubleshoot"
    echo "  ${GREEN}12${NC}) Run CI tests"
    echo "  ${YELLOW}q${NC}) Quit"
    echo ""
}

wait_for_key() {
    echo ""
    echo -e "${YELLOW}Press any key to continue...${NC}"
    read -n 1 -s
}

# Function implementations
deploy_services() {
    show_header
    echo -e "${GREEN}Deploying services...${NC}"
    echo ""
    ./deploy.sh
    wait_for_key
}

verify_deployment() {
    show_header
    echo -e "${GREEN}Verifying deployment...${NC}"
    echo ""
    ./verify.sh
    wait_for_key
}

test_failover() {
    show_header
    echo -e "${GREEN}Testing failover...${NC}"
    echo ""
    ./test-failover.sh
    wait_for_key
}

view_status() {
    show_header
    echo -e "${GREEN}Service Status:${NC}"
    echo ""
    docker-compose ps
    echo ""
    
    if [ -f .env ]; then
        source .env
        echo -e "${GREEN}Configuration:${NC}"
        echo "  Active Pool: $ACTIVE_POOL"
        echo "  Blue Image: $BLUE_IMAGE"
        echo "  Green Image: $GREEN_IMAGE"
        echo ""
        
        echo -e "${GREEN}Current Traffic:${NC}"
        response=$(curl -s -i http://localhost:8080/version 2>/dev/null || echo "")
        if [ -n "$response" ]; then
            pool=$(echo "$response" | grep -i "^X-App-Pool:" | cut -d' ' -f2- | tr -d '\r')
            release=$(echo "$response" | grep -i "^X-Release-Id:" | cut -d' ' -f2- | tr -d '\r')
            echo "  Serving from: $pool"
            echo "  Release ID: $release"
        else
            echo "  Cannot connect to service"
        fi
    fi
    
    wait_for_key
}

view_logs() {
    show_header
    echo -e "${GREEN}Which logs do you want to see?${NC}"
    echo ""
    echo "  1) All services"
    echo "  2) Nginx only"
    echo "  3) Blue app only"
    echo "  4) Green app only"
    echo ""
    read -p "Selection: " log_choice
    
    case $log_choice in
        1) docker-compose logs -f ;;
        2) docker-compose logs -f nginx ;;
        3) docker-compose logs -f blue_app ;;
        4) docker-compose logs -f green_app ;;
        *) echo "Invalid choice" ;;
    esac
}

trigger_chaos() {
    show_header
    
    if [ ! -f .env ]; then
        echo -e "${RED}Error: .env file not found${NC}"
        wait_for_key
        return
    fi
    
    source .env
    
    echo -e "${YELLOW}Trigger chaos on which pool?${NC}"
    echo ""
    echo "  1) Blue (port 8081)"
    echo "  2) Green (port 8082)"
    echo "  3) Active pool ($ACTIVE_POOL)"
    echo ""
    read -p "Selection: " chaos_choice
    
    echo ""
    echo -e "${YELLOW}Chaos mode:${NC}"
    echo "  1) Error (return 500)"
    echo "  2) Timeout (slow responses)"
    echo ""
    read -p "Selection: " mode_choice
    
    case $mode_choice in
        1) mode="error" ;;
        2) mode="timeout" ;;
        *) echo "Invalid mode"; wait_for_key; return ;;
    esac
    
    case $chaos_choice in
        1) port=8081; pool="blue" ;;
        2) port=8082; pool="green" ;;
        3) 
            if [ "$ACTIVE_POOL" = "blue" ]; then
                port=8081; pool="blue"
            else
                port=8082; pool="green"
            fi
            ;;
        *) echo "Invalid choice"; wait_for_key; return ;;
    esac
    
    echo ""
    echo -e "${YELLOW}Triggering $mode chaos on $pool (port $port)...${NC}"
    
    if curl -s -X POST "http://localhost:$port/chaos/start?mode=$mode" > /dev/null 2>&1; then
        echo -e "${GREEN}✓ Chaos triggered successfully${NC}"
        echo ""
        echo "Test failover with: curl http://localhost:8080/version"
    else
        echo -e "${RED}✗ Failed to trigger chaos${NC}"
    fi
    
    wait_for_key
}

stop_chaos() {
    show_header
    echo -e "${YELLOW}Stop chaos on which pool?${NC}"
    echo ""
    echo "  1) Blue (port 8081)"
    echo "  2) Green (port 8082)"
    echo "  3) Both"
    echo ""
    read -p "Selection: " stop_choice
    
    echo ""
    
    case $stop_choice in
        1)
            echo "Stopping chaos on blue..."
            curl -s -X POST "http://localhost:8081/chaos/stop" > /dev/null 2>&1
            echo -e "${GREEN}✓ Chaos stopped on blue${NC}"
            ;;
        2)
            echo "Stopping chaos on green..."
            curl -s -X POST "http://localhost:8082/chaos/stop" > /dev/null 2>&1
            echo -e "${GREEN}✓ Chaos stopped on green${NC}"
            ;;
        3)
            echo "Stopping chaos on both..."
            curl -s -X POST "http://localhost:8081/chaos/stop" > /dev/null 2>&1
            curl -s -X POST "http://localhost:8082/chaos/stop" > /dev/null 2>&1
            echo -e "${GREEN}✓ Chaos stopped on both pools${NC}"
            ;;
        *)
            echo "Invalid choice"
            ;;
    esac
    
    wait_for_key
}

switch_pool() {
    show_header
    
    if [ ! -f .env ]; then
        echo -e "${RED}Error: .env file not found${NC}"
        wait_for_key
        return
    fi
    
    source .env
    
    echo -e "${YELLOW}Current active pool: $ACTIVE_POOL${NC}"
    echo ""
    echo "Switch to which pool?"
    echo ""
    echo "  1) Blue"
    echo "  2) Green"
    echo ""
    read -p "Selection: " pool_choice
    
    case $pool_choice in
        1) new_pool="blue" ;;
        2) new_pool="green" ;;
        *) echo "Invalid choice"; wait_for_key; return ;;
    esac
    
    if [ "$new_pool" = "$ACTIVE_POOL" ]; then
        echo ""
        echo -e "${YELLOW}Pool $new_pool is already active${NC}"
        wait_for_key
        return
    fi
    
    echo ""
    echo -e "${YELLOW}Switching to $new_pool...${NC}"
    
    # Update .env
    sed -i.bak "s/^ACTIVE_POOL=.*/ACTIVE_POOL=$new_pool/" .env
    
    # Regenerate config
    ./setup.sh
    
    # Reload nginx
    docker-compose exec nginx nginx -s reload
    
    echo -e "${GREEN}✓ Active pool switched to: $new_pool${NC}"
    echo ""
    echo "Verify with: curl -i http://localhost:8080/version"
    
    wait_for_key
}

restart_services() {
    show_header
    echo -e "${YELLOW}Restarting services...${NC}"
    echo ""
    docker-compose restart
    echo ""
    echo -e "${GREEN}✓ Services restarted${NC}"
    wait_for_key
}

stop_services() {
    show_header
    echo -e "${RED}Stop all services?${NC}"
    echo ""
    read -p "Are you sure? (y/N): " confirm
    
    if [ "$confirm" = "y" ] || [ "$confirm" = "Y" ]; then
        echo ""
        echo "Stopping services..."
        docker-compose down
        echo -e "${GREEN}✓ Services stopped${NC}"
    else
        echo "Cancelled"
    fi
    
    wait_for_key
}

run_troubleshoot() {
    show_header
    echo -e "${GREEN}Running diagnostics...${NC}"
    echo ""
    ./troubleshoot.sh
    wait_for_key
}

run_ci_tests() {
    show_header
    echo -e "${GREEN}Running CI test suite...${NC}"
    echo ""
    if [ -f ci-test.sh ]; then
        ./ci-test.sh
    else
        echo -e "${YELLOW}ci-test.sh not found${NC}"
    fi
    wait_for_key
}

# Main loop
while true; do
    show_header
    show_menu
    read -p "Enter choice: " choice
    echo ""
    
    case $choice in
        1) deploy_services ;;
        2) verify_deployment ;;
        3) test_failover ;;
        4) view_status ;;
        5) view_logs ;;
        6) trigger_chaos ;;
        7) stop_chaos ;;
        8) switch_pool ;;
        9) restart_services ;;
        10) stop_services ;;
        11) run_troubleshoot ;;
        12) run_ci_tests ;;
        q|Q) 
            echo "Goodbye!"
            exit 0
            ;;
        *)
            echo -e "${RED}Invalid choice${NC}"
            wait_for_key
            ;;
    esac
done
