app := "build/Flare.app"
install_dir := home_directory() / "Applications"
login_agent := home_directory() / "Library/LaunchAgents/dev.jlw.flare.plist"
repo := "jordanwebster/flare"
tap := "jordanwebster/homebrew-tap"

# macOS ties privacy permissions to the signing identity. An ad-hoc signature ("-") changes with
# every build, so permissions are asked for again each time; any real certificate avoids that.
sign_id := env("SIGN_ID", `ids=$(security find-identity -v -p codesigning); for kind in "Developer ID Application" "Apple Development"; do id=$(printf '%s\n' "$ids" | awk -v k="$kind" 'index($0, k) {print $2; exit}'); [ -n "$id" ] && break; done; echo "${id:--}"`)

# List the recipes.
default:
    @just --list

# Run the tests.
test:
    swift test

# Build and sign build/Flare.app for this Mac.
build:
    swift build -c release
    @just _bundle .build/release/Flare --timestamp=none

# Build, install to ~/Applications, and start Flare.
install: build
    #!/usr/bin/env bash
    set -euo pipefail
    just _stop
    mkdir -p "{{install_dir}}"
    rm -rf "{{install_dir}}/Flare.app"
    cp -R "{{app}}" "{{install_dir}}/Flare.app"
    open "{{install_dir}}/Flare.app"
    echo "Installed {{install_dir}}/Flare.app"

# Remove the app from ~/Applications. Configuration is kept.
uninstall: _stop
    rm -rf "{{install_dir}}/Flare.app"

# Delete build output.
clean:
    swift package clean
    rm -rf build dist

# Build a universal, notarized dist/Flare-VERSION.dmg. Publishes nothing.
release version: test
    #!/usr/bin/env bash
    set -euo pipefail
    version="{{version}}"
    [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "version must look like 1.2.3" >&2; exit 1; }
    [[ -z "$(git status --porcelain)" ]] || { echo "commit or stash your changes first" >&2; exit 1; }
    security find-identity -v -p codesigning | grep "Developer ID Application" | grep -qF "{{sign_id}}" \
        || { echo "a release needs a Developer ID Application certificate" >&2; exit 1; }

    # A command that prints a credential by name, so this file never says where they are kept.
    credentials=$(git config --get flare.credentials) \
        || { echo "name a credential command: git config flare.credentials <command>" >&2; exit 1; }
    private=$(mktemp -d)
    trap 'rm -rf "$private"' EXIT
    key_id=$("$credentials" appstoreconnect/key-id)
    issuer=$("$credentials" appstoreconnect/issuer-id)

    universal=(-c release --arch arm64 --arch x86_64)
    swift build "${universal[@]}"
    just _bundle "$(swift build "${universal[@]}" --show-bin-path)/Flare" --timestamp "$version"

    dmg="dist/Flare-$version.dmg"
    rm -rf build/dmg && mkdir -p build/dmg dist
    cp -R "{{app}}" build/dmg/
    ln -s /Applications build/dmg/Applications
    hdiutil create -quiet -ov -volname Flare -srcfolder build/dmg -format UDZO "$dmg"
    codesign --force --timestamp --sign "{{sign_id}}" "$dmg"

    (umask 077; "$credentials" appstoreconnect/private-key > "$private/key.p8")
    xcrun notarytool submit "$dmg" --key "$private/key.p8" --key-id "$key_id" --issuer "$issuer" --wait --timeout 2h
    xcrun stapler staple "$dmg"
    spctl --assess --type open --context context:primary-signature --verbose "$dmg"
    echo "Ready: $dmg. Publish it with: just publish $version"

# Put a built release on GitHub and point the Homebrew cask at it.
publish version:
    #!/usr/bin/env bash
    set -euo pipefail
    version="{{version}}"
    dmg="dist/Flare-$version.dmg"
    xcrun stapler validate -q "$dmg"
    [[ -z "$(git status --porcelain)" ]] || { echo "commit or stash your changes first" >&2; exit 1; }
    git fetch -q origin main
    [[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || { echo "push main first" >&2; exit 1; }

    gh release create "v$version" "$dmg" --repo "{{repo}}" --target "$(git rev-parse HEAD)" --title "Flare $version" --generate-notes

    checkout=$(mktemp -d)
    trap 'rm -rf "$checkout"' EXIT
    gh repo clone "{{tap}}" "$checkout" -- -q
    mkdir -p "$checkout/Casks"
    sha256=$(shasum -a 256 "$dmg" | cut -d' ' -f1)
    sed -e "s/@VERSION@/$version/" -e "s/@SHA256@/$sha256/" Resources/flare.rb.in > "$checkout/Casks/flare.rb"
    git -C "$checkout" add Casks/flare.rb
    git -C "$checkout" commit -q -m "flare $version"
    git -C "$checkout" push -q origin HEAD:main

# Assemble and sign the app around a built binary.
_bundle binary timestamp version="":
    #!/usr/bin/env bash
    set -euo pipefail
    rm -rf "{{app}}"
    mkdir -p "{{app}}/Contents/MacOS" "{{app}}/Contents/Resources"
    cp "{{binary}}" "{{app}}/Contents/MacOS/Flare"
    cp Resources/Info.plist "{{app}}/Contents/Info.plist"
    cp Resources/AppIcon.icns "{{app}}/Contents/Resources/AppIcon.icns"
    if [[ -n "{{version}}" ]]; then
        plutil -replace CFBundleShortVersionString -string "{{version}}" "{{app}}/Contents/Info.plist"
        plutil -replace CFBundleVersion -string "{{version}}" "{{app}}/Contents/Info.plist"
    fi
    codesign --force --options runtime {{timestamp}} --entitlements Resources/Flare.entitlements --sign "{{sign_id}}" "{{app}}"
    codesign --verify --strict "{{app}}"
    echo "Built {{app}}"

# Stop Flare. Early versions started at login through a launch agent, which would restart it.
_stop:
    #!/usr/bin/env bash
    if [[ -f "{{login_agent}}" ]]; then
        launchctl bootout "gui/$(id -u)" "{{login_agent}}" 2>/dev/null
        rm -f "{{login_agent}}"
        echo "Removed the old login agent. Turn on Launch at Login in Flare's menu instead."
    fi
    pkill -x Flare
    while pgrep -xq Flare; do sleep 0.1; done
