SHELL := /bin/bash
APP := dist/BasaltBar.app
VERSION := $(shell plutil -extract CFBundleShortVersionString raw Info.plist)
ARCHIVE := BasaltBar-v$(VERSION)-macOS-universal.zip
FLAGS := -c release --arch arm64 --arch x86_64
export MACOSX_DEPLOYMENT_TARGET := 14.0

.PHONY: test app package
test:
	swift test

app:
	plutil -lint Info.plist
	swift build $(FLAGS)
	mkdir -p $(APP)/Contents/{MacOS,Resources}
	cp Info.plist $(APP)/Contents/
	cp Resources/BasaltBar.icns $(APP)/Contents/Resources/
	cp "$$(swift build $(FLAGS) --show-bin-path)/BasaltBar" $(APP)/Contents/MacOS/
	for arch in arm64 x86_64; do lipo -archs $(APP)/Contents/MacOS/BasaltBar | grep -qw "$$arch" || exit 1; done
	codesign --force --sign - $(APP)
	codesign --verify --strict $(APP)

package: app
	ditto -c -k --keepParent --norsrc --noextattr $(APP) dist/$(ARCHIVE)
	cd dist && shasum -a 256 $(ARCHIVE) > $(ARCHIVE).sha256
	cd dist && shasum -a 256 -c $(ARCHIVE).sha256
	unzip -tq dist/$(ARCHIVE)
