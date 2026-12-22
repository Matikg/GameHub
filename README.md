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
