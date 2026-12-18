# Grindstone

A lightweight, native macOS SwiftUI Pomodoro timer built for Mac App Store distribution (App Sandbox enabled).

## Docs
- [Project Vision & Specification](doc/PROJECT_VISION.md)
- [Architecture](doc/ARCHITECTURE.md)

## Requirements
- macOS 27.2+
- Xcode 27.2+ (Swift 6)

## Build & Test
Open `Grindstone.xcodeproj` in Xcode, or run from the command line:

```bash
# Build
xcodebuild -project Grindstone.xcodeproj -scheme Grindstone -destination 'platform=macOS' build

# Run unit tests
xcodebuild -project Grindstone.xcodeproj -scheme Grindstone -destination 'platform=macOS' test
```

# Install new dev build

```bash
cd /Users/rajibsingh/repos/grindstone

# Build a standalone Release app
xcodebuild -project Grindstone.xcodeproj -scheme Grindstone -configuration Release -derivedDataPath /tmp/GrindstoneReleaseBuild build

# Copy to /Applications (replacing any existing copy)
rm -rf /Applications/Grindstone.app
cp -R /tmp/GrindstoneReleaseBuild/Build/Products/Release/Grindstone.app /Applications/

# Launch Grindstone
open /Applications/Grindstone.app
```