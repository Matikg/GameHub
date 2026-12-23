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

## CI

The Linux job checks formatting, runs SwiftLint in strict mode and tests the
`DependencyInjection` package. When changing a version in `Mintfile`, update
the corresponding Linux release checksum in `.github/swift-tools.sha256`.

CI runs both schemes on one Intel Mac with Xcode 26.6. Keep the project in
`project.pbxproj` format so that Xcode 26 can open it. To run locally with
Xcode 26.6 or 27.3, install iOS and tvOS simulators matching the major SDK
version and run these commands from the project root:

```bash
bash .github/test-simulator.sh iOS
bash .github/test-simulator.sh tvOS
```
