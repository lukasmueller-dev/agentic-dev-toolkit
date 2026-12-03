# Handoff — fix-red-bats

## State

PR #227 conflicts with `main`. #226 brought `477dfbf` (render waits in `tests/vibe-web.bats`) and `8a8e074` (SC2016 in `tests/install.bats`). They repair the same lines in another way.

## Next action

Merge `main`. Take the `main` side in `tests/install.bats` and `tests/vibe-web.bats`. Keep only the `gpu-queue` fix and its test. Run the gate again.

## Blockers

None.
