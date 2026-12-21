---
version: 1
slug: "installer-windows-files-installer-ps1"
primary_target: "installer/windows/files/installer.ps1"
related_targets: []
---

# Windows installer window

Scope: the WinForms window in installer/windows/files/installer.ps1 (single PowerShell script, System.Drawing only).
Mode: Operate. Audience: nervous non-technical BMPCC OG owners, alone, no assistant.
Task: choose Install or Revert, flash in Camera Setup, end with Camera Setup back to normal.
States: no Camera Setup, other version, ready, leftover patch (ask first, PC-only wording), Camera Setup open,
flash in progress (3-step track), done, error.
Constraints: no downloads/extra files; self-elevating; -Snapshot renders PNG; DPI-safe; keyboard operable.

## Direction contract
THESIS: Every state is labelled the way a camera assistant labels gear, a strip of tape saying exactly what is
inside. Refuses the stacked-button wizard where PC actions and camera actions look alike.
OWN-WORLD: case-black lid band #1E2024; work ground #ECEBE6; white cases #FFFFFF with #D6D4CC hairline; label tape
#F4F2EA and black tape #1E2024 with Bahnschrift SemiBold Condensed caps, as flat square-cornered strips (user, 2026-12-21: no tear, tilt or shadow); one yellow tape
#F2C230 for the primary action and the live step; green #3D8B5A only for verified-good; red #B8392E only for errors.
Body in Segoe UI. Native buttons and layout; tape on labels only, never on every control.
STORY: The user sees what each action does to THIS PC and to the CAMERA, presses Install (or Revert), watches the
3-step tape track move PATCH IN > FLASH CAMERA > PATCH OUT, closes Camera Setup, reads Done with what to check.
FIRST VIEWPORT: lid band with name on white tape plus unofficial line; two cases side by side (THIS PC state,
CAMERA what each choice gives); full-width yellow Install button; 3-step track with running times; Revert set
apart below a hairline with its sentence; leftover-patch notice replaces the cases' top when present.
FORM: own grounded candidate 4 of 7 (camera tape labels), assigned by the roll; seed:635948dbcf2c6d35.
Raises: running times per step (j-card); Revert isolated by space (console); state by form: solid now, dashed next,
ticked done (rail); one dominant panel per state (zoo).
FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
