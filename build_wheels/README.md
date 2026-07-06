# isotree binary wheels (`isotree-bin` branch)

Machinery to build **pre-compiled `isotree` wheels** from this repo's own source, so
anyone can `pip install` isotree with **no compiler and no conda** — the goal of the
"Fast and multi-threaded Isolation Forest for everyone" proposal.

> **New here? Open [`docs/index.html`](docs/index.html) in a browser** — a plain-English,
> beginner-friendly walkthrough of everything below.

## What's here

| Path | What it is |
|------|------------|
| `wheelhouse/isotree-*.whl` | Built **macOS Apple-Silicon** wheel (multi-threaded, portable, self-contained). |
| `wheelhouse/build.log` | Log of how that wheel was built. |
| `scripts/build_macos_wheel.sh` | Builds a macOS wheel from this repo's source. |
| `scripts/smoke_test.py` | Verifies an installed wheel actually works. |
| `docs/index.html` | The beginner guide. |
| `../.github/workflows/build-wheels.yml` | Cloud pipeline: builds **Windows + Linux + Intel-Mac** wheels for Python 3.12–3.14. |

## Quick start

**Build the macOS wheel** from this checkout (needs Homebrew's `libomp` for multi-threading):

```bash
brew install libomp                                    # once
bash build_wheels/scripts/build_macos_wheel.sh         # -> build_wheels/wheelhouse/isotree-*.whl
```

**Get the Windows / Linux / Intel-Mac wheels** (cannot be built on a Mac):

```bash
git push -u origin isotree-bin
```
Then on github.com → **Actions** tab → **Build wheels** → **Run workflow**. After ~15–25 min,
download the `isotree-wheels-ALL` artifact. The pipeline is manual-trigger only.

**Use a wheel** (any platform, no compiler/conda):

```bash
python -m pip install numpy scipy pandas               # isotree's runtime deps
python -m pip install build_wheels/wheelhouse/isotree-*.whl
python build_wheels/scripts/smoke_test.py              # should print SMOKE TEST PASSED
```

## Can I build the Windows wheels on a Mac?

**No.** A wheel is compiled machine code for one OS + chip, and a Mac can only compile Mac code.
Windows and Linux wheels are built on real Windows/Linux machines via GitHub Actions
(`../.github/workflows/build-wheels.yml`).
