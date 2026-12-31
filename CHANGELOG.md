# Changelog

Based on [Keep a Changelog](https://keepachangelog.com). Versions follow [Semantic Versioning](https://semver.org).

## 1.0.0 - 2026-12-31

First public version, made from a private app.

### Added
- Settings for your own PC. The address was fixed in the code before, and nothing is sent until you fill it in.
- A pinned model download, tests, a benchmark, and CI with security scans.

### Changed
- llama.cpp comes from Homebrew and is no longer packed inside the app.
- The app has its own data folder.

### Fixed
- Long files are cut between words. Before, a word could be split over two parts.
- Excel files saved as UTF-16 XML are refused, because the check for unsafe XML could not read them.
- Stopping an answer at a bad moment can't close the app any more.

### Removed
- Dictation, because it needed a second app.
