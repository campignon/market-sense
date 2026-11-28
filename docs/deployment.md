# Publishing a MarketSense release

For future releases, `docs/releases/vX.Y.Z.md` is the source of truth for the GitHub release description.

1. After validating the version, finalize the notes with the applicable limitations. Describe only the automated checks and in-game scenarios confirmed by publication time.
2. Include the finalized file in the release commit, then tag that commit `vX.Y.Z`.
3. Use the Markdown from the tagged commit as the GitHub release description. Retrieve it with `git show vX.Y.Z:docs/releases/vX.Y.Z.md` and verify that the description matches it exactly before publishing.

Published version tags are immutable. Make any later documentation corrections in a subsequent commit.
