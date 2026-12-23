## Swift tooling with Mint

The repository uses [Mint](https://github.com/yonaskolb/Mint) to pin the versions of SwiftLint and SwiftFormat in `Mintfile`. Run the following commands from the repository root.

### Setup

1. Install Mint with Homebrew:
   ```bash
   brew install mint
   ```
2. Install the versions listed in `Mintfile`:
   ```bash
   mint bootstrap
   ```

### Run the tools

Check the code with SwiftLint using the shared `.swiftlint.yml` configuration:

```bash
mint run swiftlint lint
```

Check formatting using the shared `.swiftformat` configuration:

```bash
mint run swiftformat . --lint
```

To apply formatting changes, run:

```bash
mint run swiftformat .
```

The Xcode project also uses the SwiftLint build tool plugin when building its targets.

## Phone to Apple TV connection

The `LocalConnection` package connects phones to the Apple TV over the local network, or directly (peer-to-peer) when they do not share Wi-Fi.

- `HubHost` runs on the Apple TV. It opens a room with a 4-digit code and exchanges messages with up to 8 players.
- `HubClient` runs on the phone. It lists nearby Apple TVs, joins with the code and reconnects by itself.
- `Payload` carries any `Codable` message, so each game defines its own. Messages sent while a player is away are lost: send the current game state on every `playerConnected` event. An encoded message can have up to 180 KB, creating a larger `Payload` throws an error.
- `ConnectionDemo` is a separate library with the sample question round shown by both apps.

The Bonjour service type `_gamehub._tcp` is set in both `HubConfiguration` and `Config/Info.plist`. Traffic is not encrypted.

Run the package tests on the Mac:

```bash
swift test --package-path LocalConnection
```
