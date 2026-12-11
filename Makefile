APP_NAME := Flare
BUNDLE := build/$(APP_NAME).app
INSTALL_DIR := $(HOME)/Applications
INSTALL_APP := $(INSTALL_DIR)/$(APP_NAME).app
PLIST_LABEL := dev.jlw.flare
LAUNCH_AGENT := $(HOME)/Library/LaunchAgents/$(PLIST_LABEL).plist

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
	@codesign --force --sign - "$(BUNDLE)"
	@echo "Built $(BUNDLE)"

install: bundle
	@mkdir -p "$(INSTALL_DIR)"
	@pkill -x "$(APP_NAME)" 2>/dev/null || true
	@rm -rf "$(INSTALL_APP)"
	@cp -R "$(BUNDLE)" "$(INSTALL_APP)"
	@codesign --force --sign - "$(INSTALL_APP)"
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
