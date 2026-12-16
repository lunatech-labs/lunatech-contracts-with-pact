# Contract testing with Pact: every demo command is a make target.
# Run `make` (or `make help`) to list them.

SHELL := /bin/bash
.DEFAULT_GOAL := help
MAKEFLAGS += --no-print-directory

SBT ?= sbt -batch -Ddemo.target=target/demo
BRANCH ?= main
# The broker's port on this machine; every command (and the provider test) follows it.
export BROKER_PORT ?= 9292
export PACT_BROKER_URL ?= http://localhost:$(BROKER_PORT)

# Fail with a clear message when a required variable is missing.
require = $(if $($(1)),,$(error $(1) is required, e.g. make $@ $(1)=$(2)))

.PHONY: help demo demo-auto down doctor up reset consumer-publish provider-verify deploy goto

help: ## List the commands
	@echo "Contract testing with Pact: storefront (consumer) -> product-catalogue (provider)"
	@echo
	@if [ -t 1 ]; then b=$$'\e[1m'; r=$$'\e[0m'; fi; \
	  grep -E '^[a-zA-Z_-]+:.*## ' $(MAKEFILE_LIST) | awk -v b="$$b" -v r="$$r" 'BEGIN {FS = ":.*## "} {printf "  %s%-18s%s %s\n", b, $$1, r, $$2}'
	@echo
	@echo "Start here:  make demo"

## ---------------------------------------------------------------- what you run

demo: doctor ## Guided demo: Enter at each step (FROM=2b: start at an act, VERBOSE=1: all output)
	@scripts/demo.sh $(if $(VERBOSE),--verbose) $(if $(FROM),--from $(FROM))

demo-auto: doctor ## The whole demo without pauses (about 3 minutes); fails on any unexpected outcome
	@scripts/demo.sh --auto $(if $(VERBOSE),--verbose)

down: ## Stop the Pact Broker
	@source scripts/lib.sh && compose down

## ---------------------------------------------------------------- used by the demo

doctor:
	@scripts/doctor.sh

up:
	@source scripts/lib.sh && compose up -d --wait && compose --profile tools pull -q pact-broker-cli && ensure_environments
	@echo "Pact Broker is up: $(PACT_BROKER_URL)  (environments: test, production)"

# Empty broker, original code.
reset:
	@source scripts/lib.sh && compose down -v
	@scripts/goto.sh start
	@$(MAKE) up

# Run the storefront's pact test, which writes the contract, then publish it.
consumer-publish:
	$(call require,VERSION,1.0.0)
	@rm -rf storefront/target/pacts
	@$(SBT) "storefront/testOnly storefront.CatalogueClientPactSuite"
	@echo "Contract written: storefront/target/pacts/storefront-product-catalogue.json"
	@source scripts/lib.sh && broker_publish storefront/target/pacts/storefront-product-catalogue.json "$(VERSION)" "$(BRANCH)"

# Verify the contracts against the real catalogue and publish the result.
provider-verify:
	$(call require,VERSION,2.0.0)
	@PROVIDER_VERSION="$(VERSION)" PROVIDER_BRANCH="$(BRANCH)" \
	  $(SBT) "productCatalogue/testOnly catalogue.CataloguePactVerificationSuite"

# can-i-deploy, and only if yes, record-deployment.
deploy:
	$(call require,APP,storefront)
	$(call require,VERSION,1.0.0)
	$(call require,ENV,test)
	@scripts/deploy.sh "$(APP)" "$(VERSION)" "$(ENV)"

# Put the code at a demo step: start, 2a, 2b, 3a, 3b, 4a, 4b, 4c.
goto:
	$(call require,STEP,3b)
	@scripts/goto.sh "$(STEP)"
