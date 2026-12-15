FLUTTER ?= flutter
DEVICE ?= 26cdc930d3217ece

.DEFAULT_GOAL := run
.PHONY: run run-release build-release build-bundle devices

run:
	$(FLUTTER) run $(if $(strip $(DEVICE)),-d "$(DEVICE)")

run-release:
	$(FLUTTER) run --release $(if $(strip $(DEVICE)),-d "$(DEVICE)")

build-release:
	$(FLUTTER) build apk --release --split-per-abi --obfuscate --split-debug-info=build/debug-info

build-bundle:
	$(FLUTTER) build appbundle --release --obfuscate --split-debug-info=build/debug-info

devices:
	$(FLUTTER) devices
