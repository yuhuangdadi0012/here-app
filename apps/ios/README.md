# Here iOS App

Apple-first client for Here, built with SwiftUI.

## Current status

The native SwiftUI app now includes authentication, Keychain session persistence, place discovery, photo publishing, a reviewed public memory feed and a life-map profile with private/public moderation states. The repository also keeps an `XcodeGen` project spec for reproducible project generation.

## Requirements

1. Xcode 16+
2. XcodeGen

## Generate the project

```bash
xcodegen generate
open Here.xcodeproj
```
