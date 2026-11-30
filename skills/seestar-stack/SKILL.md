---
name: seestar-stack
description: Stack Seestar deep-sky FITS light frames for a selected target and session in Siril. Use for Seestar preprocessing, registration, and stacking from a mounted telescope, backup, or local folder.
---

# Stack Seestar light frames in Siril

Use Siril’s light-only preprocessing workflow for ordinary Seestar deep-sky captures. For an intentional mosaic or a request to use separate calibration frames, choose a workflow that supports those inputs. [Siril’s Seestar tutorial](https://siril.org/tutorials/seestar/)

1. Identify the individual FITS lights for the requested target and session. On mounted Seestar storage, look in `MyWorks/<target>_sub`. Check filenames and FITS metadata such as `OBJECT`, `DATE-OBS`, `EXPTIME`, and filter information as needed. Convert UTC header timestamps to the session’s local time when selecting an observing night. Avoid mixing filters, sessions outside the request, or existing Seestar stacks. Count the selected frames.
2. Create a fresh project directory with a `lights/` subdirectory. Copy only the selected FITS lights there, leaving the source intact. Point Siril at the project root. Use a fresh working directory for a retry if an earlier run left intermediate sequences.
3. In Siril 1.4 or later, enable `Seestar_Preprocessing` in the Scripts preferences and run it from the Scripts menu. For terminal execution, locate `siril-cli` on PATH or at `/Applications/Siril.app/Contents/MacOS/siril-cli` on macOS. Use the installed Seestar script if available. The command block below is the upstream v1.3 sequence, which can be saved as a plain-text `.ssf` file. Run `siril-cli -d "$project" -s "$script" > "$project/siril.log" 2>&1` with absolute paths. An offline run can use `-o`. If the CLI cannot access its usual settings, pass `-i` with the path to an existing writable temporary INI initialized with `[misc]`. [Siril script documentation](https://siril.readthedocs.io/en/stable/scripts/Script-files.html) · [Upstream Seestar script](https://gitlab.com/free-astro/siril-scripts/-/blob/main/preprocessing/Seestar_Preprocessing.ssf)

```text
# SeeStar_Preprocessing v1.3
# (C) Cyril Richard
# SPDX-License-Identifier: GPL-3.0-or-later
requires 1.2.0
cd lights
link light -out=../process
cd ../process
calibrate light -debayer
register pp_light -2pass
seqapplyreg pp_light -filter-round=2.5k
stack r_pp_light rej 3 3 -norm=addscale -output_norm -rgb_equal -out=result
mirrorx_single result
load result
save ../$OBJECT:%s$_$STACKCNT:%d$x$EXPTIME:%d$sec_T$CCD-TEMP:%d$degC_$DATE-OBS:dm12$
close
```

4. Verify that the run succeeded and that the project-root FITS opens as an RGB image. Inspect the log and FITS header to confirm the number stacked and total exposure. Report selected and stacked counts, any frame losses, and paths to the linear FITS and log. Keep the script’s default roundness filter for the first run. If it drops many frames, inspect registration and frame quality before deciding whether to relax it.
5. Keep the delivered FITS linear. If the user requests a preview, save a separate image using Siril’s linked autostretch or Generalized Hyperbolic Stretch. Tune GHS for the current data. Siril’s display-mode Autostretch is for viewing, while the `autostretch` command changes the loaded pixels. [Siril’s stretching guide](https://siril.readthedocs.io/en/stable/processing/stretching.html) · [Siril command reference](https://siril.readthedocs.io/en/stable/Commands.html)
