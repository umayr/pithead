# `make` lists the targets. `make check` is what CI runs.

VERSION ?= 0.0.0
ARCHS   ?= $(shell uname -m)
APP     := build/Pithead.app
DMG     := build/Pithead-$(VERSION).dmg

# The Command Line Tools keep Swift Testing where SwiftPM doesn't look. Xcode needs none of this.
CLT := /Library/Developer/CommandLineTools
ifeq ($(shell xcode-select -p),$(CLT))
TEST_FLAGS := -Xswiftc -F$(CLT)/Library/Developer/Frameworks \
	-Xlinker -rpath -Xlinker $(CLT)/Library/Developer/usr/lib
endif

.DEFAULT_GOAL := help

.PHONY: help
help: ## List the targets
	@awk -F ':.*## ' '/^[a-z-]+:.*## / { printf "  %-10s %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

.PHONY: fmt
fmt: ## Format the code
	swift format --in-place --parallel --recursive Package.swift Sources Support Tests

.PHONY: lint
lint: ## Check the formatting and style
	swift format lint --strict --parallel --recursive Package.swift Sources Support Tests

.PHONY: test
test: ## Run the tests. With MAILPIT=<path of mailpit>, also those that need a server
	swift test $(TEST_FLAGS)

.PHONY: check
check: lint test ## Run lint and test

# Each architecture has its own build folder, because one build for both needs Xcode.
.PHONY: build
build: build/Pithead.icns ## Build build/Pithead.app
	for arch in $(ARCHS); do \
		swift build -c release --product Pithead --arch $$arch --scratch-path .build/$$arch || exit 1; \
	done
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	lipo -create $(ARCHS:%=.build/%/release/Pithead) -output $(APP)/Contents/MacOS/Pithead
	cp Support/Info.plist $(APP)/Contents/
	plutil -replace CFBundleShortVersionString -string $(VERSION) $(APP)/Contents/Info.plist
	plutil -replace CFBundleVersion -string $(VERSION) $(APP)/Contents/Info.plist
	cp build/Pithead.icns LICENSE $(APP)/Contents/Resources/
	codesign --force --options runtime --sign - $(APP)

build/Pithead.icns: Support/icon.swift
	swift Support/icon.swift build/Pithead.iconset
	iconutil --convert icns build/Pithead.iconset --output $@

.PHONY: dmg
dmg: build ## Build a disk image with the app
	rm -rf build/dmg
	mkdir build/dmg
	cp -R $(APP) build/dmg/
	ln -s /Applications build/dmg/Applications
	hdiutil create -volname Pithead -srcfolder build/dmg -format UDZO -ov -quiet $(DMG)

.PHONY: install
install: build ## Build, copy to /Applications and start
	-osascript -e 'quit app id "ca.ushd.pithead"'
	rm -rf /Applications/Pithead.app
	cp -R $(APP) /Applications/
	open /Applications/Pithead.app

.PHONY: clean
clean: ## Delete everything built
	rm -rf .build build
