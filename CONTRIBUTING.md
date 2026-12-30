# Contributing

## Publishing a campaign release

Add or update the campaign's entry in `releases.json` and open a pull request:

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

`version` is the release date plus a counter. The archive must already be served at `url`.

## Changing camusup

```sh
shellcheck camusup tests/test.sh
sh tests/test.sh
```

Before publishing clients for workspace joins, run the Camus Hub build and the campaign switch test from its checkout with `CAMUSUP_BIN=/absolute/path/to/camusup node_modules/.bin/vitest run tests/e2e/campaign-switch.test.ts`. It serves both archives locally and verifies registration, dispatch and switching with the real installer.

To release, bump `VERSION` in `camusup` and push a matching `v<version>` tag.
