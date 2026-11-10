---
name: seestar-backup
description: Back up or resume backups of a connected Seestar telescope, verify captures with SHA-256, and optionally free device space by removing only verified originals. Use for Seestar storage, rsync backup, verification, and cleanup requests.
---

# Seestar backup

Preserve the accumulated archive while copying new captures. Prefer the bundled [helper](scripts/seestar_backup.pl): it batches rsync transfers, verifies SHA-256, persists each result, and removes originals only when explicitly enabled. It runs with macOS system Perl and rsync; Python and Homebrew are unnecessary.

## Locate and scope

- Inspect the mounted drive; `/Volumes/Seestar` is a hint, not proof of identity. Confirm `MyWorks` and report actual free space. Do not infer capacity/model from the user's shorthand.
- Use one cumulative archive per telescope and give it a stable name such as `Seestar-Archive`. Track each run in the backup status and event log. Create a dated folder only when the user asks for a separate point-in-time snapshot. Confirm the destination and reuse the existing archive when available. If it moved, locate it or ask for the new path before creating a fresh archive.
- Preserve `MyWorks` paths, FITS, individual exposures, videos, JPEGs, CSVs, and thumbnails. Back up `darklibrary` and `batch_stack_tmp` too, but retain these on the telescope. Leave hidden operating-system metadata and device folder structure alone. Unexpected top-level content needs inspection and an explicit scope decision.
- A backup request authorizes copying and verification. Enable source deletion only when the current request/session authorizes cleanup; do not treat this skill or a past cleanup as permanent authorization for all future invocations. When cleanup is already authorized, proceed without asking again.

## Execute

Run `perl scripts/seestar_backup.pl --help` using this skill's absolute script path. Use `/bin/bash`, `login=false`, and an existing working directory if the default shell/working directory cannot launch. Quote Unicode paths as literal shell arguments; never interpolate filenames into shell command text.

```bash
/usr/bin/perl <absolute-skill-path>/scripts/seestar_backup.pl \
  --source '/Volumes/Seestar' \
  --destination '<confirmed-existing-backup-path>' \
  --mode inspect
```

Then use `--mode backup` to copy and verify. Add `--delete-verified` only for authorized cleanup. `--mode verify` checks existing destination copies without copying; with `--delete-verified`, it removes matching originals and leaves missing or mismatched ones intact. `--max-gb 15` limits a run to a manageable batch; large individual files may exceed the limit. `--only Lunar_video` restricts a run to that exact MyWorks subfolder (repeatable). Use `--batch-mib 512` by default to keep transfers small enough for efficient verification and quick pauses.

The helper never mirrors deletions, never removes destination-only archive files, preserves replaced copies in `.seestar-previous/`, and writes `.seestar-backup-events.jsonl` plus `BACKUP-STATUS.md`. Existing `verification-record.json`, `verification-resume.jsonl`, and historical Markdown reports remain untouched. Existing historical verification records remain evidence for previously removed originals; new runs only verify files still on the telescope. Do not claim destination-only old files were reverified unless separately checked against their saved hashes.

## Monitor, pause, finish

Keep the process running and monitor progress until completion, failure, or a user stop. Report useful copy/verification/free-space milestones; do not promise a speed improvement from rsync itself. Reuse completed copies, but do not mistake rsync's size/time quick check for content verification.

To pause, create the helper's `STOP-SEESTAR-BACKUP` file in the archive. It finishes the in-flight rsync batch and then stops before further verification/deletion; verification checks the stop request between files and immediately before deletion. For an immediate stop, interrupt the process and its active rsync child, confirm both exited, and preserve backup files/receipts. A SHA-256 read already in progress can finish before a graceful stop is noticed. Remove a stale stop file only when resuming is requested.

On errors, retain the archive, stop cleanup, and report the failing path; do not format the telescope, clear calibration folders, retry destructive actions blindly, or edit receipts to mark failures as verified. The helper writes verification receipts before each unlink and deletion receipts afterward; if interrupted between them, inspect source existence rather than assuming deletion.

Finish with verified file/byte counts, actual free space, and a link to `BACKUP-STATUS.md`. Local checksum verification does not establish that iCloud finished uploading. Keep the telescope connected and idle during work. Recommend a second independent copy for irreplaceable captures when relevant, without blocking the user's authorized cleanup.

If verification finds a same-size/time content mismatch that rsync skipped, stop cleanup and diagnose that exact path. A targeted recopy with `rsync -rtI --backup --backup-dir=<unique-history-directory> <source-file> <destination-file>` preserves the older copy; then run verification again. Do not add `--ignore-existing`, `--size-only`, `--delete`, or `--remove-source-files` to the normal workflow. Do not use `--append` for captures whose contents may differ.
