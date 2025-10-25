.PHONY: help setup deploy test clean logs status reload switch-pool

help:
	@echo "Blue/Green Deployment - Available Commands:"
	@echo ""
	@echo "  make setup        - Generate nginx configuration"
	@echo "  make deploy       - Deploy all services"
	@echo "  make test         - Run failover tests"
	@echo "  make clean        - Stop and remove all containers"
	@echo "  make logs         - View logs from all services"
	@echo "  make status       - Show service status"
	@echo "  make reload       - Reload nginx configuration"
	@echo "  make switch-pool  - Switch active pool (requires POOL=blue|green)"
	@echo ""

setup:
	@echo "Generating nginx configuration..."
	@bash setup.sh

deploy:
	@echo "Deploying services..."
	@bash deploy.sh

test:
	@echo "Running failover tests..."
	@bash test-failover.sh

clean:
	@echo "Cleaning up..."
	@docker-compose down -v
	@rm -f nginx.conf
	@echo "Cleanup complete"

logs:
	@docker-compose logs -f

status:
	@docker-compose ps

reload:
	@echo "Reloading nginx..."
	@docker-compose exec nginx nginx -s reload
	@echo "Nginx reloaded"

switch-pool:
	@if [ -z "$(POOL)" ]; then \
		echo "Error: POOL parameter required. Usage: make switch-pool POOL=blue"; \
		exit 1; \
	fi
	@echo "Switching to pool: $(POOL)"
	@sed -i.bak 's/^ACTIVE_POOL=.*/ACTIVE_POOL=$(POOL)/' .env
	@$(MAKE) setup
	@$(MAKE) reload
	@echo "Active pool switched to: $(POOL)"
