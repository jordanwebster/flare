APP_NAME := Flare
BUNDLE := build/$(APP_NAME).app
INSTALL_DIR := $(HOME)/Applications
INSTALL_APP := $(INSTALL_DIR)/$(APP_NAME).app
PLIST_LABEL := dev.jlw.flare
LAUNCH_AGENT := $(HOME)/Library/LaunchAgents/$(PLIST_LABEL).plist

# macOS ties privacy permissions to the signing identity. An ad-hoc signature ("-") changes with
# every build, so permissions are asked for again each time; any real certificate avoids that.
SIGN_ID ?= $(or $(shell security find-identity -v -p codesigning | awk '/Developer ID Application/ {print $$2; exit}'),$(shell security find-identity -v -p codesigning | awk '/Apple Development/ {print $$2; exit}'),-)

.PHONY: test build bundle install uninstall run clean

test:
	swift test

build:
	swift build -c release

bundle: build
	@rm -rf "$(BUNDLE)"
	@mkdir -p "$(BUNDLE)/Contents/MacOS" "$(BUNDLE)/Contents/Resources"
	@cp .build/release/$(APP_NAME) "$(BUNDLE)/Contents/MacOS/$(APP_NAME)"
	@cp Resources/Info.plist "$(BUNDLE)/Contents/Info.plist"
	@cp Resources/AppIcon.icns "$(BUNDLE)/Contents/Resources/AppIcon.icns"
	@codesign --force --options runtime --entitlements Resources/Flare.entitlements --sign "$(SIGN_ID)" "$(BUNDLE)"
	@echo "Built $(BUNDLE)"

install: bundle
	@mkdir -p "$(INSTALL_DIR)"
	@pkill -x "$(APP_NAME)" 2>/dev/null || true
	@rm -rf "$(INSTALL_APP)"
	@cp -R "$(BUNDLE)" "$(INSTALL_APP)"
	@echo "Installed $(INSTALL_APP)"

install-launchagent: install
	@mkdir -p "$(HOME)/Library/LaunchAgents"
	@printf '%s\n' \
	  '<?xml version="1.0" encoding="UTF-8"?>' \
	  '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
	  '<plist version="1.0">' \
	  '<dict>' \
	  '  <key>Label</key><string>$(PLIST_LABEL)</string>' \
	  '  <key>ProgramArguments</key><array><string>$(INSTALL_APP)/Contents/MacOS/$(APP_NAME)</string></array>' \
	  '  <key>RunAtLoad</key><true/>' \
	  '  <key>KeepAlive</key><true/>' \
	  '</dict>' \
	  '</plist>' > "$(LAUNCH_AGENT)"
	@launchctl bootout gui/$$(id -u) "$(LAUNCH_AGENT)" 2>/dev/null || true
	@launchctl bootstrap gui/$$(id -u) "$(LAUNCH_AGENT)"
	@echo "Loaded LaunchAgent $(LAUNCH_AGENT)"

uninstall:
	@launchctl bootout gui/$$(id -u) "$(LAUNCH_AGENT)" 2>/dev/null || true
	@rm -f "$(LAUNCH_AGENT)"
	@pkill -x "$(APP_NAME)" 2>/dev/null || true
	@rm -rf "$(INSTALL_APP)"

run: install
	@open "$(INSTALL_APP)"

clean:
	swift package clean
	rm -rf build
