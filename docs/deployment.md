# Publishing a MarketSense release

For future releases, `docs/releases/vX.Y.Z.md` is the source of truth for the GitHub release description.

## Check disenchanting data before each release

From the repository root, run `--check` before each MarketSense release. Also check when DisenchantBuddy publishes a new tag, Forever gets a new build, or a change to disenchanting is reported. Players receive the tables with the addon.

The check uses Python 3.9+, Git and a standalone Lua 5.1+ interpreter. On Windows, if `lua -v` fails, set `LUA` in the same PowerShell window using the full path to your installed `lua.exe`. Replace the example path below with yours.

```powershell
$env:LUA = 'C:\Tools\Lua\lua.exe'
& $env:LUA -v
```

Both `--check` and `--write` use this setting. You can also pass `--lua "C:\Tools\Lua\lua.exe"` for a single command. When using `LUA`, run the Lua tests in PowerShell with `& $env:LUA Tests/run.lua`.

Use the DisenchantBuddy release tag for `--tag` and the full Forever client build for `--build`. This example uses the versions recorded in the header of `MarketSense/Data/DisenchantData.lua`.

```sh
python scripts/update_disenchant.py --check --tag v2.9.0 --build 1.60.1.71139
```

When checking a newer tag or build, substitute its value. Review the diff. If it is empty, the data check is complete. If you accept changes, run `--write` with the same tag and build. It verifies the hashes of the reviewed inputs and installs the tables offline.

```sh
python scripts/update_disenchant.py --write --tag v2.9.0 --build 1.60.1.71139
```

The maintenance guide covers prerequisites, failed checks and the review required for removed levels or restrictions. [Disenchanting data maintenance](disenchanting-data.md#review-and-regenerate)

## Check the farming catalogue before each release

Prepare a fresh Everloot candidate and review its changes against the pinned ForeverDB metadata. Use the saved pages to verify the exact revision before tagging. Keep raw pages, review candidates and credentials local. [Refresh and review procedure](farming-data.md#rebuild-or-update)

## Validate the addon

Check the installed catalogue against the reviewed source and run both test suites for every release, even when the data is unchanged. Check affected items in Forever after a data update.

```sh
python -B scripts/update_farming.py --check
lua Tests/run.lua
python -B -m unittest discover -s Tests -p "test_*.py"
```

## Package the addon

Keep development reports, experimental scripts, scan extracts, local caches and prompts outside the published source and release ZIP.

Use a clean checkout of the release tag so that the root `LICENSE` matches the tagged addon. From the repository root, build the installable ZIP in PowerShell.

```powershell
git diff --quiet HEAD -- MarketSense LICENSE
if ($LASTEXITCODE) { throw 'The addon or license differs from the checked-out revision.' }
$version = (Select-String -Path MarketSense/MarketSense.toc -Pattern '^## Version: (.+)$').Matches.Groups[1].Value
$tag = "v$version"
if ((git rev-parse HEAD) -ne (git rev-parse "$tag^{commit}")) { throw 'Check the release tag and TOC version.' }
$name = "MarketSense-$version"
New-Item -ItemType Directory -Force -Path dist | Out-Null
git -c core.autocrlf=false archive --format=zip "--output=dist/$name.zip" --prefix=MarketSense/ --add-file=LICENSE "${tag}:MarketSense"
if ($LASTEXITCODE) { throw 'Packaging failed.' }
tar -tf "dist/$name.zip"
```

Check that the ZIP has a single `MarketSense/` folder containing the matching TOC, every file it loads and the five license and notice files (`LICENSE`, `THIRD_PARTY_NOTICES.md`, `Libs/LibAHTab/LICENSE`, `Data/DisenchantBuddy-LICENSE.txt` and `Data/Farming-NOTICES.txt`). Preserve the public-domain notice and credits in `Libs/LibStub/LibStub.lua`. Upload only the installable ZIP. Keep the review files in `dist/` local.

Link the public release tag next to the addon download. GitHub offers the tagged repository as **Source code (zip)** and **Source code (tar.gz)** automatically. Include the addon source, both generators, the disenchanting Lua reader, the reviewed farming input `scripts/data/farming.json` and their instructions in the tag. Keep access to the matching sources and necessary inputs available for as long as the installer is offered. [Redistribution notices](../MarketSense/THIRD_PARTY_NOTICES.md) · [GPLv3, sections 1 and 6(d)](https://www.gnu.org/licenses/gpl-3.0.html)

## Publish the release notes

1. After validating the version, finalize the notes with the applicable limitations and a link to the source at `https://github.com/campignon/market-sense/tree/vX.Y.Z`, using the actual release tag. Describe only the automated checks and in-game scenarios confirmed by publication time.
2. Include the finalized file in the release commit, then tag that commit `vX.Y.Z`.
3. Use the Markdown from the tagged commit as the GitHub release description. Retrieve it with `git show vX.Y.Z:docs/releases/vX.Y.Z.md` and verify that the description matches it exactly before publishing.

Published version tags are immutable. Make any later documentation corrections in a subsequent commit.
