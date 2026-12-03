.PHONY: build app install dmg icon clean

# Compile only (debug), to check that the code builds.
build:
	swift build

# build/Syshot.app, universal, ad-hoc signed unless SIGN_IDENTITY is set.
app:
	./scripts/build-app.sh

# Build for this Mac, install into /Applications and relaunch.
install:
	./scripts/install.sh

# build/Syshot-<version>.dmg for distribution.
dmg:
	./scripts/make-dmg.sh

# Regenerate Resources/AppIcon.icns from Resources/MenuBarIcon.svg.
icon:
	mkdir -p build
	swift scripts/make-icon.swift
	iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns

clean:
	rm -rf build .build
