FLUTTER ?= flutter
DEVICE ?= 26cdc930d3217ece

.DEFAULT_GOAL := run
.PHONY: run devices

run:
	$(FLUTTER) run $(if $(strip $(DEVICE)),-d "$(DEVICE)")

devices:
	$(FLUTTER) devices
