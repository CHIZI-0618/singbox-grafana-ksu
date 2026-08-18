# Destructive Command Security Review

Reviewed: 2026-08-18

## Executive summary

No `dd` command exists in the module or workstation scripts. No critical or
high-severity issue was found. Two medium-severity deletion-scope weaknesses
were found and fixed: `make clean` could target a caller-owned `build`
directory outside the repository, and device-side recursive removals did not
independently reject path traversal or intermediate symbolic links.

## Findings

### DSR-001 (Medium): `make clean` was relative to the caller

The old clean recipe ran `rm -rf -- build`. When invoked as
`make -f /path/to/Makefile clean` from another directory, it removed that
directory's `build` tree instead of this repository's build output.

Fixed in `Makefile:3` and `Makefile:16` by deriving the Makefile directory and
using the absolute repository build path. A dry run from `/tmp` resolved the
target to `/home/kay/singbox-grafana-ksu/build`.

### DSR-002 (Medium): Runtime recursive deletion trusted composed paths

Installer cleanup and replacement paths were quoted, so an undefined variable
could not turn into an unquoted shell expansion. However, an empty version or
plugin identifier could broaden a deletion within the persistent state tree,
and a tampered value containing `..` could escape it. An intermediate symbolic
link under the runtime or plugin directory could also resolve a descendant
outside the intended tree. These scripts run as root, increasing the impact.

Fixed in `module/common.sh:78-123` by validating path components and routing
device-side file and tree deletion through guards that require a non-empty
descendant of the persistent state directory, reject `.` and `..`, and compare
the physical parent path. `module/common.sh:150` also rejects symbolic links in
the managed directory layout. Installer and uninstall call sites now use the
guarded helpers.

Regression coverage in `scripts/test-config-generation.sh` verifies that an
allowed tree is removed, an undefined runtime version is rejected, and empty,
parent-directory, and symbolic-link escape paths are rejected.
`scripts/validate.sh:53-58` prevents direct module `rm -rf` or `dd` commands
from being reintroduced.

## Remaining destructive commands

- `scripts/build.sh` removes only `$ROOT/build`; `ROOT` is derived with
  `set -euo pipefail` from the script location.
- `scripts/test-config-generation.sh` removes only a directory returned by
  `mktemp -d` after successful assignment.
- `Makefile` now removes only the absolute repository build directory.
- The module's only raw recursive removal is inside `safe_remove_tree` after
  the state-path checks pass.

## Residual risk

The state directory is root-owned and mode `0700`. A process that already has
root access could race a checked path between verification and deletion or
tamper with other root-owned files. That attacker is already outside the
module's privilege boundary; eliminating such races would require descriptor-
relative filesystem APIs unavailable to these portable Android shell scripts.

## Verification

The following commands passed after the fixes:

```sh
./scripts/build.sh
./scripts/validate.sh
./scripts/test-config-generation.sh
./scripts/verify-upstream.sh
```
