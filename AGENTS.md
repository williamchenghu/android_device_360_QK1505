## Ways of working (Git & Pull Requests)

Applies to all three QK1505 repositories (`android_device_360_QK1505`, `android_kernel_360_QK1505`, `proprietary_vendor_360_QK1505`):

- **Default working branch**: `lineage-21.0`.
- **PR-only — never commit or push directly to `lineage-21.0`**: Always branch off `origin/lineage-21.0` onto a short-lived feature branch (`feat/...`, `fix/...`, `chore/...`, `docs/...`), push the feature branch, and open a Pull Request into `lineage-21.0`.
- **Squash-merge & delete feature branch**: Always squash-merge PRs and delete the feature branch on merge (`gh pr merge --squash --delete-branch`). Linear history and auto-branch-deletion are enforced on GitHub.
- **Never modify `lineage-15.1`**: Locked read-only as the legacy hardware reference (`prebuilt/kernel` / `dtb_48.dts` / `partitions`).
- **Never SSH into MBP (`lineage-build`)**: Strictly forbidden for any build, sync, or artifact pull. Always give the user the exact commands to run on MBP and wait for them to relay the resulting images to Omarchy.
- **Hard safety locks**: Keep `lk2nd 23.1` permanently at `/boot+0..512 KiB` (`boot.img < 63.5 MiB`), keep `FTS_AUTO_UPGRADE_EN 0` and `FTS_GESTURE_EN 0` in the Linux 4.9 kernel, and preserve `dt_size=0` on all boot/recovery images.

## Agent skills

### Issue tracker

Issues are tracked in GitHub Issues (`williamchenghu/android_device_360_QK1505`) via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Default five canonical triage roles (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context layout (`GLOSSARY.md` and `docs/adr/` at the repo root). See `docs/agents/domain.md`.
