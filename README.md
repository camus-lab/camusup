# camusup

Installs the Camus contributor CLI and keeps it up to date.

## Install

```sh
curl -fsSL https://github.com/camus-lab/camusup/releases/latest/download/camusup | sh -s -- update
```

Then add `~/.camus/bin` to your `PATH`. Needs `curl`, `tar` and `python3` on macOS or Linux, plus `xz` on Linux.

## Usage

Open the selected campaign run on its destination Hub and copy its join URL. The URL identifies one campaign, rung, release, and run.

```sh
camusup join 'https://hub.example/api/v1/join-targets/<sha256>.json'
camus next
camus release
```

To switch campaigns in the same workspace, use the other run's join URL. The workspace keeps its signing identity. A join URL pins the descriptor bytes, contributor archive, and Hub origin. A missing old run fails instead of joining a replacement. If `CAMUS_SERVER` points to a different Hub, unset it before joining. A failed join leaves the previous launcher active. After an interruption, `camus` or `camusup list` checks whether the workspace committed the join and restores the matching active version.

```sh
camusup <campaign>   # install or update a campaign's CLI and make it active
camusup list         # show installed releases
camusup update       # update camusup itself
```

The campaign install command reads [`releases.json`](releases.json). Immutable descriptor joins use the pinned Hub descriptor and verify its digest and the archive SHA-256; they do not consult the release manifest. Nothing updates on its own.

### Public Alpen EE runs

With camusup 0.2.1 or later, choose v2.0, v2.1 or v2.2 from the [Hub](https://camushub.onrender.com/c/alpen-statediff/v2).

```sh
camusup join https://camushub.onrender.com/alpen-v2/v2.2/join
camus v2 alpen22 board
```

These three URLs use the published Alpen client from the manifest. The client confirms the Hub target and saves a private profile under `~/camus-runs/alpen20`, `alpen21` or `alpen22`. Repeating the command reuses that profile. Each v2.0 participant has an independent history. The other two versions share work within their respective runs.

To uninstall, delete `~/.camus`.

## License

Licensed under either of [Apache License 2.0](LICENSE-APACHE) or [MIT](LICENSE-MIT), at your option.
