.PHONY: all dist install icon button login trust fn-quiet wave start stop uninstall clean

APP := build/ClaudeDictate.app
DEST := $(HOME)/Applications/Claude Dictate.app
# Its name before it had spaces.
OLD := $(HOME)/Applications/ClaudeDictate.app
BIN := $(APP)/Contents/MacOS/ClaudeDictate
# A fixed certificate lets macOS keep the permissions across builds.
CERT := ClaudeTouchBar Local Signing
SIGN := $(shell security find-identity -p codesigning | grep -q "$(CERT)" && echo "$(CERT)" || echo -)
SRC := $(wildcard Sources/*.swift)
MOD := mod/.claude-plugin/plugin.json mod/hooks/hooks.json mod/hooks/register.ts

all: $(BIN)

$(BIN): $(SRC) $(MOD) Resources/Info.plist Resources/AppIcon.icns
	rm -rf $(APP)
	@mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	swiftc -O -o $(BIN) $(SRC)
	cp Resources/Info.plist $(APP)/Contents/Info.plist
	cp Resources/AppIcon.icns $(APP)/Contents/Resources/
	rsync -a --exclude types --exclude .DS_Store mod $(APP)/Contents/Resources/
	codesign --force --sign "$(SIGN)" $(APP)

# A zip for GitHub releases that runs on Apple silicon and Intel.
dist: all
	for a in arm64 x86_64; do swiftc -O -target $$a-apple-macosx13.0 -o build/ClaudeDictate-$$a $(SRC) || exit 1; done
	lipo -create build/ClaudeDictate-arm64 build/ClaudeDictate-x86_64 -output $(BIN)
	codesign --force --sign "$(SIGN)" $(APP)
	rm -f build/ClaudeDictate.zip
	ditto -c -k --keepParent $(APP) build/ClaudeDictate.zip

install: all
	@mkdir -p ~/Applications ~/.claude-dictate/session && chmod 700 ~/.claude-dictate
	rm -rf "$(DEST)" "$(OLD)"
	cp -R $(APP) "$(DEST)"
	# Or Spotlight lists the app twice.
	rm -rf $(APP)
	# Or the app can go missing from the Apps view.
	touch "$(DEST)"
	if [ -f $(AGENT) ]; then cp Resources/login.plist $(AGENT); fi

# Draws the app icon again, after a change to scripts/icon.swift.
icon:
	swift scripts/icon.swift Resources/AppIcon.icns

# Optional: the Dictate Quick Action, for a Touch Bar button.
button:
	python3 scripts/quickaction.py
	/System/Library/CoreServices/pbs -update

# Opens Dictate whenever you log in.
AGENT := $(HOME)/Library/LaunchAgents/dev.local.ClaudeDictate.plist
login:
	@mkdir -p ~/Library/LaunchAgents
	cp Resources/login.plist $(AGENT)
	-launchctl bootout gui/$$(id -u)/dev.local.ClaudeDictate.login 2>/dev/null
	launchctl bootstrap gui/$$(id -u) $(AGENT)

# Once: answer "Yes, I trust this folder", then type /exit.
trust:
	@mkdir -p ~/.claude-dictate/session
	cd ~/.claude-dictate/session && claude

# Pressing fn leaves the Touch Bar as it is.
fn-quiet:
	@mkdir -p build
	clang -framework Foundation -o build/fnquiet scripts/fnquiet.m && build/fnquiet

# Shows the wave for four seconds, without the microphone.
wave:
	printf '{"type":"wave"}' | nc -U ~/.claude-dictate/sock

start:
	open -gj "$(DEST)"

stop:
	printf '{"type":"quit"}' | nc -U ~/.claude-dictate/sock

uninstall:
	-$(MAKE) stop
	-launchctl bootout gui/$$(id -u)/dev.local.ClaudeDictate.login
	rm -f $(AGENT)
	rm -rf "$(DEST)" "$(OLD)" ~/Library/Services/Dictate.workflow ~/.claude-dictate
	-tccutil reset All dev.local.ClaudeDictate

clean:
	rm -rf build
