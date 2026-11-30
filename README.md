# Seestar skills for Codex

[Seestar Backup](skills/seestar-backup/SKILL.md) copies and verifies captures from a mounted Seestar telescope on macOS. It includes a Perl helper that can remove verified originals when you explicitly request cleanup.

[Seestar Photometry](skills/seestar-photometry/SKILL.md) marks orange variable stars for logging in an active Seestar session. Seestar shows a green ring around each marked star and displays **Recording** in its details.

[Seestar Stack](skills/seestar-stack/SKILL.md) aligns and stacks Seestar FITS light frames in Siril and verifies the resulting linear FITS.

<p><img src="docs/images/photometry-field.jpg" width="250" alt="Seestar photometry field with orange variable-star circles and green logging rings"></p>
<p><img src="docs/images/photometry-recording.jpg" width="450" alt="GP And magnitude plot with the green Recording indicator and Cancel Logging button"></p>

## Install

Accept the GitHub repository invitation first. Give Codex the private repo URL and ask:

> Clone this private repository with my GitHub credentials and run `make install SKILL=seestar-backup` from its root. Install the skill only.

If `make` is unavailable, copy the entire `skills/seestar-backup` folder into `~/.agents/skills/` after checking that the destination does not already exist.

You can also clone the repo yourself and run `make install SKILL=seestar-backup` from its root. The installer copies the entire skill, including its helper, to `~/.agents/skills/seestar-backup`. To install for just one project, set `SKILLS_DIR` to that project's `.agents/skills` directory. If the destination exists, move it aside before installing a new copy. Open a new Codex chat and invoke `$seestar-backup` when you're ready to use it.

To install the photometry skill, run `make install SKILL=seestar-photometry`. In a new Codex chat with Seestar photometry running, ask “Use `$seestar-photometry` to start logging all orange stars in the current Seestar view.”

To install the stacking skill, run `make install SKILL=seestar-stack`. In a new Codex chat, ask “Use `$seestar-stack` to stack my Seestar FITS lights for this target and observing night.” See the [Seestar Stack skill](skills/seestar-stack/SKILL.md) for the Siril workflow.

## Add another skill

Add a folder under `skills/` with a `SKILL.md` whose name matches the folder. Keep any scripts and references inside that folder. Install it with `make install SKILL=<folder-name>`.
