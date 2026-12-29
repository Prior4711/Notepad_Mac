# Contributing

Thanks for your interest in Notepad++ Mac!

## Building and Testing

Requirements: macOS 12+, Xcode Command Line Tools (`clang++`, `make`, `libtool`).

```sh
./scripts/build.sh
./scripts/test.sh
RUN_GUI_TESTS=1 ./scripts/test.sh   # optional GUI smoke test (needs window server)
./scripts/package.sh                # creates dist/Notepad++-<version>.zip/.dmg
```

## Pull Requests

- Keep changes focused; describe the behaviour and the tests you ran.
- New features and bug fixes should come with a headless test switch in
  `app/main.mm` (see `docs/en/TESTS.md` and `scripts/test.sh`).
- Update the relevant documentation under `docs/de/` and `docs/en/` when user
  visible behaviour changes.
- Do not modify the bundled third-party sources under `src/` unless updating
  the dependency; note the change in the commit message.
- Follow the existing style in `app/main.mm` (Objective-C++/ARC, `L()` for
  user-visible strings with German translations, static helpers before
  `AppDelegate`).

## Reporting Issues

Please include macOS version, steps to reproduce, expected vs. actual
behaviour, and whether the issue happens in a packaged build or a local
`./scripts/build.sh` build.
