# playit-termux

Unofficial build scripts that cross-compile the official [playit-agent](https://github.com/playit-cloud/playit-agent) for Android and package it as Termux `.deb` files, so you can expose local servers (Minecraft, web, TCP/UDP services) from your phone with [playit.gg](https://playit.gg).

> This project is not affiliated with playit.gg. It only builds the upstream source for Termux.

## What you get

Each package installs two binaries into `$PREFIX/bin`:

| Binary | Description |
|---|---|
| `playitd` | The background daemon that actually runs your tunnels |
| `playit-cli` | Terminal UI / CLI that talks to `playitd` over IPC (also available as `playit`) |

Supported architectures: `aarch64`, `arm`, `x86_64`, `i686`.

## Install

1. Download the `.deb` matching your device from the **playit-termux-debs** artifact of the latest GitHub Actions run (or build it yourself, see below). Most modern phones need `aarch64`. Check with `uname -m`.
2. Install it in Termux:

```bash
pkg install ./playit_<version>_aarch64.deb
```

## Usage

`playitd` runs the tunnels and `playit-cli` is the control panel. Using explicit paths keeps everything inside Termux:

```bash
mkdir -p ~/.config/playit_gg
```

**Start the daemon** (foreground, press `Ctrl+C` to stop the tunnel):

```bash
termux-wake-lock
playitd --secret-path ~/.config/playit_gg/playit.toml --socket-path $PREFIX/tmp/playitd.sock
```

**Open the CLI** in a second Termux session:

```bash
playit-cli --socket-path $PREFIX/tmp/playitd.sock
```

On first run the CLI shows a **claim link**. Open it in a browser, log in to playit.gg and approve the agent. Then create a tunnel on the playit.gg dashboard and share the public address it gives you. The secret is saved to the file above, so you only claim once.

Use `playit-cli -s` to print logs to stdout instead of the TUI.

### Run in the background

```bash
termux-wake-lock
nohup playitd --secret-path ~/.config/playit_gg/playit.toml --socket-path $PREFIX/tmp/playitd.sock > ~/playitd.log 2>&1 &
```

Closing `playit-cli` does not stop the tunnel, because it lives in `playitd`.

### Stop the tunnel

```bash
pkill playitd
termux-wake-unlock
```

### Handy aliases

Add to `~/.bashrc`:

```bash
alias pon='termux-wake-lock; nohup playitd --secret-path ~/.config/playit_gg/playit.toml --socket-path $PREFIX/tmp/playitd.sock > ~/playitd.log 2>&1 &'
alias poff='pkill playitd; termux-wake-unlock'
```

### Tips

- Disable battery optimization for Termux, otherwise Android may kill the daemon.
- Use `tmux` (`pkg install tmux`) if you want to detach and keep `playitd` running in the foreground.
- Your local service must listen on the port your tunnel points to (for example `25565` for Minecraft Java).

## Build it yourself

Everything is built by GitHub Actions (`.github/workflows/build-termux.yml`). To build locally you need Linux, Rust (via rustup), `dpkg-dev`, and `curl`/`unzip`.

```bash
bash ./build.sh          # clones playit-agent, downloads NDK r27c, builds all 4 targets
bash ./package-debs.sh   # creates target/debs/playit_<version>_<arch>.deb
```

By default the latest upstream release tag is built and the `.deb` is named after it (for example `playit_2.1.1_aarch64.deb`). To build a specific upstream tag or override the package version:

```bash
PLAYIT_VERSION=v2.1.0 bash ./build.sh
PLAYIT_DEB_VERSION=2.1.0 bash ./package-debs.sh
```

### How the build works

- Uses Android NDK **r27c** with API level 21.
- Linkers are set through `CARGO_TARGET_<TRIPLE>_LINKER` environment variables. This is intentional: upstream ships its own `.cargo/config`, which would otherwise take precedence over a generated `config.toml` and make cargo fall back to the host linker.
- Packages are built with `dpkg-deb` and install under `/data/data/com.termux/files/usr`.

## Troubleshooting

| Problem | Fix |
|---|---|
| Stuck on "Waiting for frontend secret provisioning over IPC" | Run `playit-cli` with the same `--socket-path` as `playitd` and complete the claim |
| Socket or permission errors | Pass `--socket-path $PREFIX/tmp/playitd.sock` to both commands |
| Tunnel dies when the app is closed | Use `termux-wake-lock`, disable battery optimization, or run inside `tmux` |
| Linker errors such as `unable to find library -llog` during build | Make sure you use the current `build.sh` (NDK linkers via env vars) |

## License

The build scripts in this repository are provided as-is. `playit-agent` is developed by playit.gg under its own license, see the [upstream repository](https://github.com/playit-cloud/playit-agent).
