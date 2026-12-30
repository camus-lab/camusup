# camusup

Installs the Camus contributor CLI and keeps it up to date.

## Install

```sh
curl -fsSL https://github.com/camus-lab/camusup/releases/latest/download/camusup | sh -s -- update
```

Then add `~/.camus/bin` to your `PATH`. Needs `curl`, `tar` and `python3` on macOS or Linux, plus `xz` on Linux.

## Usage

```sh
camusup join alpen-statediff --rung public
camus next
camus release
camusup join circle-packing --rung n26
camus next
```

Run both joins in the same directory to reuse your workspace identity. Join needs a compatible campaign archive and Hub. It uses the archive origin by default. Set `--hub <url>` to select a Hub or add `--release v1.0 --run default` to require a specific run. If `CAMUS_SERVER` points elsewhere, unset it or update it to match before joining. Repeating the same join keeps your current lease. If validation or registration fails, the previous launcher stays active. The launcher is shared across workspaces, so rejoin when returning to a workspace that needs another client. After an interruption, `camus` or `camusup list` checks whether the workspace committed the join and restores the matching active version.

```sh
camusup <campaign>   # install or update a campaign's CLI and make it active
camusup list         # show installed releases
camusup update       # update camusup itself
```

Each release is downloaded from the campaign's Hub and checked against the sha256 in [`releases.json`](releases.json). Nothing updates on its own.

To uninstall, delete `~/.camus`.

## License

Licensed under either of [Apache License 2.0](LICENSE-APACHE) or [MIT](LICENSE-MIT), at your option.
