# petal

**A bonsai in your terminal that grows while you work.**

Leave `petal` open in a corner of your screen. Each half hour you spend at your Mac, the tree puts out a new branch. Every tree grows from its own random seed, so no two gardens look alike. It follows the real seasons: cherry blossom in spring, deep green in summer, red and gold in autumn, and bare branches with snow in winter. Step away for a few minutes and the petals begin to fall.

![a cherry bonsai in spring](docs/preview.png)

![the same tree through the year](docs/seasons.png)

## Install

**macOS 13 or later**, Apple Silicon or Intel, in Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/binaryofbaaj/petal/main/install.sh | sh
```

Then open a new terminal tab and run:

```sh
petal
```

**Windows 10 or 11**, in PowerShell or Windows Terminal:

```powershell
irm https://raw.githubusercontent.com/binaryofbaaj/petal/main/install.ps1 | iex
```

**From source:** `git clone https://github.com/binaryofbaaj/petal && cd petal && make install` (on Windows, with [Swift](https://www.swift.org/install/windows/) installed: `.\build.ps1`)

**Uninstall:** `rm ~/.local/bin/petal && rm -rf ~/.local/state/petal` (on Windows: `Remove-Item -Recurse $env:LOCALAPPDATA\Programs\petal`)

## Use

```sh
petal                   # open your garden
petal --once            # print the tree and exit
petal --season autumn   # see it in another season
petal --hours 80        # see what it will look like after 80 hours of growth (nothing is saved)
petal --replant         # start again from a new seed
```

| Key | Action |
| --- | --- |
| `space` | Shake the tree |
| `s` | Preview the seasons, then return to the real one |
| `q`, `Esc` | Quit (your tree is saved) |

## How it grows

- It grows only while `petal` is open and you're actually at your Mac. It checks how long it has been since your last key press or mouse movement; it can't see what you type.
- A new branch appears about every **30 minutes** of activity. A full tree has around 160 branches, which is a few weeks of normal use. The status line shows how long it has grown and when the next branch is due.
- After **5 minutes** away, petal goes into resting mode and the petals (or leaves, or snow) start to fall.
- Your garden is a tiny file, `~/.local/state/petal/garden.json`, that holds the seed and the hours grown. Nothing leaves your Mac.

## How it's drawn

`Sources/Tree.swift` grows the whole tree from the seed when it's planted: a leaning trunk in a few curving segments, then branches breadth-first, each with a birth time. `Sources/Scene.swift` draws the branches with bark texture that tapers toward the tips, foliage pads like clouds on the outer branches, the pot and moss, and falling particles that drift on a gentle wind and settle on the pot and the table.

## Build

```sh
make            # .build/petal
make install    # ~/.local/bin/petal
make dist       # universal release package: dist/petal-macos.tar.gz
.\build.ps1 -Package   # Windows release package: dist\petal-windows-x64.zip
```
