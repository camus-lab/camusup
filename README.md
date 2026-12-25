# camusup

Installs the Camus contributor CLI and keeps it up to date.

## Install

```sh
curl -fsSL https://github.com/camus-lab/camusup/releases/latest/download/camusup | sh -s -- update
```

Then add `~/.camus/bin` to your `PATH`. Needs `curl`, `tar` and `python3` on macOS or Linux, plus `xz` on Linux.

## Usage

```sh
camusup <campaign>   # install or update a campaign's CLI and make it active
camusup list         # show installed releases
camusup update       # update camusup itself
```

Each release is downloaded from the campaign's Hub and checked against the sha256 in [`releases.json`](releases.json). Nothing updates on its own.

To uninstall, delete `~/.camus`.

## License

Licensed under either of [Apache License 2.0](LICENSE-APACHE) or [MIT](LICENSE-MIT), at your option.
