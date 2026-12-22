# Contributing

Bug reports, ideas and pull requests are welcome.

## Reporting a bug

Open an [issue](https://github.com/filipebatista/videosmith/issues/new/choose) and fill in the bug report form. The log helps most: open it with the button next to **Clear**, then press **Copy**. It contains file names and folder paths, so remove anything private.

## Making a change

1. For anything larger than a small fix, open an issue first so we can agree on the approach.
2. Fork the repository, then build the app as described in [Build from source](docs/technical.md#build-from-source). `build.sh` replaces the copy of Videosmith in `~/Applications`.
3. Make the change. The [Architecture](docs/technical.md#architecture) section explains how the code is organized.
4. Run `tests/cli-test.sh`, and add a check when you change how files are converted, named or saved.
5. If you changed the window, try it in light and dark mode and add a screenshot to the pull request.
6. Open a pull request that says what changed and why.

Please keep it simple: the app has no package dependencies, supports macOS 12 and later, and builds with plain `swiftc`.

## License

Contributions are accepted under the [Apache License 2.0](LICENSE), the license of the project.
