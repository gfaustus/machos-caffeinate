.PHONY: build test app dmg install uninstall clean

INSTALL_DIR ?= /Applications

build:
	swift build

test:
	swift test

app:
	./scripts/build-app.sh

dmg: app
	./scripts/build-dmg.sh

install: app
	rm -rf "$(INSTALL_DIR)/KeepAlive.app"
	cp -R "dist/KeepAlive.app" "$(INSTALL_DIR)/KeepAlive.app"
	rm -rf "$(HOME)/Applications/KeepAlive.app"
	@echo "Installed $(INSTALL_DIR)/KeepAlive.app"

uninstall:
	rm -rf "$(INSTALL_DIR)/KeepAlive.app" "$(HOME)/Applications/KeepAlive.app"

clean:
	rm -rf .build dist