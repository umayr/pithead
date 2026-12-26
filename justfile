app := "build/Pithead.app"
# The Command Line Tools keep Swift Testing where SwiftPM doesn't look. Xcode doesn't need these flags.
clt := "/Library/Developer/CommandLineTools/Library/Developer"
testing := if path_exists(clt / "Frameworks/Testing.framework") == "true" { "-Xswiftc -F" + clt + "/Frameworks -Xlinker -F" + clt + "/Frameworks -Xlinker -rpath -Xlinker " + clt + "/Frameworks -Xlinker -rpath -Xlinker " + clt + "/usr/lib" } else { "" }

# List the commands
default:
    @just --list

# Run the tests
test:
    swift test {{testing}}

# Build build/Pithead.app, signed for this Mac only
build:
    swift build -c release --product Pithead
    rm -rf {{app}}
    mkdir -p {{app}}/Contents/MacOS {{app}}/Contents/Resources
    cp "$(swift build -c release --show-bin-path)/Pithead" {{app}}/Contents/MacOS/
    cp Support/Info.plist {{app}}/Contents/
    test -d build/Pithead.iconset || swift Support/icon.swift build/Pithead.iconset
    iconutil -c icns build/Pithead.iconset -o {{app}}/Contents/Resources/Pithead.icns
    codesign --force --sign - --options runtime {{app}}

# Build, copy to /Applications and start it
install: build
    -osascript -e 'quit app id "ca.ushd.pithead"'
    rm -rf /Applications/Pithead.app
    cp -R {{app}} /Applications/
    open /Applications/Pithead.app
