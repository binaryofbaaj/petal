SWIFTC ?= xcrun swiftc
PREFIX ?= $(HOME)/.local
export MACOSX_DEPLOYMENT_TARGET = 13.0
COMMON = -swift-version 5 -O -parse-as-library -module-cache-path .build/module-cache
SOURCES := $(wildcard Sources/*.swift)

.build/petal: $(SOURCES) Makefile
	@mkdir -p .build
	$(SWIFTC) -target $(shell uname -m)-apple-macosx$(MACOSX_DEPLOYMENT_TARGET) $(COMMON) $(SOURCES) -o $@

# One binary for Apple Silicon and Intel Macs, packaged as the installer expects.
.PHONY: dist install uninstall
dist: $(SOURCES) Makefile
	@mkdir -p .build/universal
	$(SWIFTC) -target arm64-apple-macosx$(MACOSX_DEPLOYMENT_TARGET) $(COMMON) $(SOURCES) -o .build/universal/petal-arm64
	$(SWIFTC) -target x86_64-apple-macosx$(MACOSX_DEPLOYMENT_TARGET) $(COMMON) $(SOURCES) -o .build/universal/petal-x86_64
	lipo -create .build/universal/petal-arm64 .build/universal/petal-x86_64 -output .build/universal/petal
	codesign --force --sign - .build/universal/petal
	@rm -rf dist && mkdir -p dist/petal/bin && cp .build/universal/petal dist/petal/bin/
	tar -czf dist/petal-macos.tar.gz -C dist petal
	@shasum -a 256 dist/petal-macos.tar.gz

install: .build/petal
	mkdir -p "$(PREFIX)/bin"
	cp .build/petal "$(PREFIX)/bin/petal"
	@echo "Installed: $(PREFIX)/bin/petal"

uninstall:
	rm -f "$(PREFIX)/bin/petal"
