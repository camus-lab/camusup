# camusup

Installer for the Camus contributor CLI. It downloads a campaign's CLI release from its Hub, checks it against the sha256 listed in this repository, and keeps each version side by side.

## Install

```sh
mkdir -p ~/.camus/bin
curl -fsSL https://raw.githubusercontent.com/camus-lab/camusup/main/camusup -o ~/.camus/bin/camusup
chmod +x ~/.camus/bin/camusup
export PATH="$HOME/.camus/bin:$PATH"
```

Add the `export` line to your shell profile to keep it. Requires `curl`, `tar` and `python3` on macOS or Linux, plus `xz` on Linux.

## Use

```sh
camusup <campaign>   # install the current release for a campaign and make it active
camusup list         # show installed releases; * marks the active one
camus --help         # the installed CLI
```

Run `camusup <campaign>` again to update. Nothing updates on its own.

## What it does

1. Reads [`releases.json`](releases.json) from this repository.
2. Downloads the campaign's release archive from its Hub and stops unless its sha256 matches `releases.json`.
3. Downloads Node 24.19.0 from nodejs.org if that exact version is not already on your PATH, and checks its sha256.
4. Unpacks the release to `~/.camus/versions/<campaign>/<version>/` and points `~/.camus/bin/camus` at it.

The archive comes from the Hub and its checksum comes from here, so a changed archive is rejected unless this repository's history changes too.

Set `CAMUS_HOME` to use a directory other than `~/.camus`.

## Publishing a release

Campaign operators add or update one entry in `releases.json`:

```json
{
  "<campaign>": {
    "version": "2026-12-25.1",
    "url": "https://<hub>/contributor/<revision>-<sha256>.tar.gz",
    "sha256": "<sha256 of the archive>",
    "node": "24.19.0"
  }
}
```

`version` is the release date plus a counter. `url` must be HTTPS.
