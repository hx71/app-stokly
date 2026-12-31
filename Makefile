FLUTTER ?= flutter
DEVICE ?= 1665325658008736

.DEFAULT_GOAL := run
.PHONY: run run-release build-release build-apk-small build-bundle clean devices

run:
	$(FLUTTER) run $(if $(strip $(DEVICE)),-d "$(DEVICE)")

run-release:
	$(FLUTTER) run --release $(if $(strip $(DEVICE)),-d "$(DEVICE)")

build-release:
	$(FLUTTER) build apk --release --split-per-abi --obfuscate --split-debug-info=build/debug-info --tree-shake-icons

build-apk-small:
	$(FLUTTER) build apk --release --target-platform=android-arm64 --obfuscate --split-debug-info=build/debug-info --tree-shake-icons

build-bundle:
	$(FLUTTER) build appbundle --release --obfuscate --split-debug-info=build/debug-info --tree-shake-icons

clean:
	$(FLUTTER) clean

devices:
	$(FLUTTER) devices
