# setup-carbium

Installs the `carbium` command line in a GitHub Actions job and puts it on `PATH` for the steps after it. It runs on
Linux (x64 and arm64, glibc or musl), macOS (Intel and Apple silicon) and Windows (x64 and arm64) runners.

## Usage

```yaml
steps:
  - id: carbium
    uses: carbium-sh/setup-carbium@v1
    with:
      version: 0.1.0 # optional, default: latest
  - run: carbium rpc getSlot
    env:
      CARBIUM_KEY: ${{ secrets.CARBIUM_KEY }}
```

Store your service key (`c_serv_...`) as a repository secret and pass it in `CARBIUM_KEY`, never on the command line.

| Input | Default | What it does |
|---|---|---|
| `version` | `latest` | The version to install: `0.1.0`, `v0.1.0` or `cli-v0.1.0`. `latest` is the latest `carbium` on npm. |

| Output | What it is |
|---|---|
| `version` | The installed version. |
| `path` | The full path of the `carbium` binary. |

## How it verifies

The action downloads `SHA256SUMS` and then the binary for the runner (`carbium-<os>-<arch>`) from the `cli-v<version>`
release of [carbium-sh/carbium-js](https://github.com/carbium-sh/carbium-js/releases), over HTTPS only. It installs
nothing unless `SHA256SUMS` has exactly one line for that binary, the hash matches, and `carbium --version` prints the
requested version. The binary then goes into the runner's tool cache, and a later run with the same version reuses it.
To install from your own HTTPS mirror of the release downloads, set `CARBIUM_DOWNLOAD_BASE`.

To check where the binary was built, verify its attestation in a later step:

```yaml
  - run: gh attestation verify "${{ steps.carbium.outputs.path }}" --repo carbium-sh/carbium-js
    env:
      GH_TOKEN: ${{ github.token }}
```

## Notes

- The standalone binary has no Carbon Stream. For `carbium stream`, install the npm package with its native client:
  `npm install -g carbium @triton-one/yellowstone-grpc` (linux-x64 and macOS).
- In an Alpine container, run `apk add curl libstdc++ libgcc` before this action.

## License

MIT
