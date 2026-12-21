---
name: BMPCC OG HDMI Menu
description: Windows installer window for an unofficial BMPCC OG firmware mod, labelled like gear in a camera case.
colors:
  case-black: "#1E2024"
  lid-text: "#B9B7B0"
  work-ground: "#ECEBE6"
  case-white: "#FFFFFF"
  hairline: "#D6D4CC"
  label-tape: "#F4F2EA"
  muted-ink: "#5F5E58"
  gaffer-yellow: "#F2C230"
  gaffer-yellow-hover: "#E6B41E"
  gaffer-yellow-down: "#D4A412"
  off: "#DAD8D0"
  dash-grey: "#A9A79F"
  verified-green: "#2F7A4C"
  fault-red: "#B8392E"
  button-hover: "#F4F3EF"
  button-down: "#E6E4DD"
  button-line: "#9C9A92"
typography:
  display:
    fontFamily: "Bahnschrift SemiBold Condensed, Segoe UI Semibold"
    fontSize: "17pt"
    fontWeight: 600
  label:
    fontFamily: "Bahnschrift SemiBold Condensed, Segoe UI Semibold"
    fontSize: "10.5pt"
    fontWeight: 600
  title:
    fontFamily: "Bahnschrift SemiBold Condensed, Segoe UI Semibold"
    fontSize: "11pt"
    fontWeight: 600
  action:
    fontFamily: "Bahnschrift SemiBold, Segoe UI Semibold"
    fontSize: "13pt"
    fontWeight: 600
  body:
    fontFamily: "Segoe UI"
    fontSize: "10pt"
    fontWeight: 400
  body-strong:
    fontFamily: "Segoe UI Semibold"
    fontSize: "10pt"
    fontWeight: 600
  small:
    fontFamily: "Segoe UI"
    fontSize: "9pt"
    fontWeight: 400
rounded:
  none: "0px"
  case: "6px"
spacing:
  tight: "6px"
  related: "12px"
  gutter: "14px"
  case-inset: "16px"
  action: "20px"
  section: "24px"
  divider: "26px"
  window: "28px"
components:
  button-primary:
    backgroundColor: "{colors.gaffer-yellow}"
    textColor: "{colors.case-black}"
    typography: "{typography.action}"
    rounded: "{rounded.none}"
    height: "58px"
  button-primary-hover:
    backgroundColor: "{colors.gaffer-yellow-hover}"
  button-primary-active:
    backgroundColor: "{colors.gaffer-yellow-down}"
  button-primary-disabled:
    backgroundColor: "{colors.off}"
    textColor: "{colors.case-black}"
  button-secondary:
    backgroundColor: "{colors.case-white}"
    textColor: "{colors.case-black}"
    typography: "{typography.body-strong}"
    rounded: "{rounded.none}"
    height: "40px"
  button-secondary-hover:
    backgroundColor: "{colors.button-hover}"
  button-secondary-active:
    backgroundColor: "{colors.button-down}"
  button-secondary-disabled:
    backgroundColor: "{colors.work-ground}"
  case:
    backgroundColor: "{colors.case-white}"
    textColor: "{colors.case-black}"
    rounded: "{rounded.case}"
    padding: "16px"
  lid:
    backgroundColor: "{colors.case-black}"
    textColor: "{colors.lid-text}"
    padding: "24px 28px"
    height: "112px"
  tape-black:
    backgroundColor: "{colors.case-black}"
    textColor: "{colors.label-tape}"
    typography: "{typography.label}"
    padding: "4px 10px"
  tape-white:
    backgroundColor: "{colors.label-tape}"
    textColor: "{colors.case-black}"
    typography: "{typography.display}"
    padding: "4px 10px"
  step-now:
    backgroundColor: "{colors.gaffer-yellow}"
    textColor: "{colors.case-black}"
    typography: "{typography.title}"
    height: "48px"
  step-done:
    backgroundColor: "{colors.label-tape}"
    textColor: "{colors.case-black}"
    typography: "{typography.title}"
    height: "48px"
  step-todo:
    backgroundColor: "{colors.work-ground}"
    textColor: "{colors.muted-ink}"
    typography: "{typography.title}"
    height: "48px"
---

# Design System: BMPCC OG HDMI Menu

## Overview

**Creative North Star: "The Camera Case"**

The installer is a camera case opened on a bench. A case-black lid band carries the product name on a strip of white paper tape; below it, on a warm grey work ground, white cases hold the facts, each labelled the way a camera assistant labels gear: a strip of hand-torn tape, slightly crooked, saying exactly what is inside. One strip of gaffer yellow marks what to do now. Everything else is a plain Windows control.

The window is narrow (620px logical), single-column and calm. Each view has one dominant panel and one yellow thing. What happens to THIS PC and what happens to the CAMERA are always shown apart, because the user is flashing firmware on a camera they care about and must never confuse the two. The three-step track (installer, user, installer) is visible in every view so the user always knows whose turn it is.

Scope: this system covers the Windows installer window only, drawn with WinForms and System.Drawing from a single PowerShell script. Layout values are 96-dpi logical pixels scaled by the screen DPI; font sizes are points and scale on their own.

**Key Characteristics:**
- Case-black lid band, warm grey ground, white cases with a hairline edge.
- Tape labels in Bahnschrift SemiBold Condensed caps, torn at both ends, tilted under a degree and a half.
- Exactly one gaffer-yellow element per view: the primary action, or the live step while flashing.
- Green only for verified-good, red only for faults; yellow never warns.
- Native flat buttons and Segoe UI body text; tape is for labels, never for controls.

## Colors

A near-neutral camera-case palette with one loud working colour and two strictly semantic ones.

### Primary
- **Gaffer Yellow** (gaffer-yellow): the primary button and the live step of the track, nothing else. Hover darkens to gaffer-yellow-hover, press to gaffer-yellow-down; a disabled primary goes to off grey.

### Secondary
- **Verified Green** (verified-green): ticks and status text for things the installer has checked and found good ("10.2 found, normal"), done-step ticks, and the edge of an ok notice.
- **Fault Red** (fault-red): errors only: the edge of a bad notice, a failed step outline and its text, a "Not found" status.

### Neutral
- **Case Black** (case-black): the lid band, all body ink, the black label tape, and the edge of a warn notice.
- **Lid Grey** (lid-text): the unofficial line on the lid band.
- **Work Ground** (work-ground): the window background; also the disabled secondary button.
- **Case White** (case-white): cases, notices, the big flash/done case, secondary buttons.
- **Hairline** (hairline): case edges, the separator above Revert, the rule inside the flash case.
- **Label Tape** (label-tape): white paper tape (name, version, done steps) and the text on black tape.
- **Muted Ink** (muted-ink): row captions inside cases, the three-steps hint, to-come step text.
- **Dash Grey** (dash-grey): the dashed outline of a to-come step.
- **Button Line / Hover / Down** (button-line, button-hover, button-down): secondary button border and its pointer states.

### Named Rules
**The One Strip Of Yellow Rule.** Each view has exactly one yellow element. On the ready view it is Install; when a leftover-patch fix is offered the fix button takes the yellow and Install drops to secondary; on the flash view the live step is yellow and no button is; on the done view it is Close.

**The Yellow Never Warns Rule.** Warnings are case-black, good is green, faults are red. Yellow means "act here" and nothing else.

**The No Colour Alone Rule.** Every coloured state also says it in words (and green good carries a tick), so meaning never rests on colour.

## Typography

**Label Font:** Bahnschrift SemiBold Condensed (falls back to Segoe UI Semibold)
**Action Font:** Bahnschrift SemiBold (falls back to Segoe UI Semibold)
**Body Font:** Segoe UI

**Character:** Condensed DIN-style caps read like a label maker on tape; Segoe UI keeps the explanations native and quiet.

### Hierarchy
- **Display** (label font, 600, 17pt, caps): the product name on the lid tape only.
- **Title** (label font, 600, 11pt, caps): step names in the track ("1  ADD PATCH").
- **Label** (label font, 600, 10.5pt, caps): every tape label: case names, notice titles, version tape.
- **Action** (Bahnschrift SemiBold, 600, 13pt, caps): primary button text.
- **Body** (Segoe UI, 400, 10pt): notice and case explanations, the Revert sentence. Wraps to the case width.
- **Body Strong** (Segoe UI Semibold, 10pt): status values in cases, the live flash status line, secondary button text.
- **Small** (Segoe UI, 9pt): row captions, step sub-lines with running times, the hint, the lid's unofficial line.

### Named Rules
**The Tape Speaks Caps Rule.** Bahnschrift appears only on tape and on the primary button, always in capitals. Sentences are Segoe UI in sentence case.

## Layout

One fixed-width column: window 620px logical, 28px side padding (564px inner). Height follows the view and the window scrolls rather than growing past the screen's working area. The lid band is 112px tall at the top of every view.

Ready view, top to bottom: lid; 24px; either two cases side by side (THIS PC, CAMERA; 140px tall, 14px gutter) or one notice that replaces them; 20px; full-width primary (58px); 12px; hint; 6px; step track (48px, three equal tapes, 8px gaps); 26px; hairline separator; 16px; Revert sentence on the left, Revert button (206 by 40px) on the right; 26px bottom.

Flash and done views: lid; 24px; step track at the top; 16px; one big case owning the window; 18px; right-aligned buttons (Back and Close sit 12px apart). Inside cases: tape at 14px from the top-left, content starts at about 48-52px, 16px inner side padding.

### Named Rules
**The One Dominant Panel Rule.** Each state shows one main panel: the cases, a notice in their place, or the big flash/done case. Never a notice and the cases together.

**The Revert Apart Rule.** Revert always sits below a hairline, separated by space, with its own sentence. It is always visible on the ready view.

## Elevation & Depth

Flat. Cases and buttons sit on the ground with a hairline and no shadow. The only depth is under tape: a soft three-layer drop (offsets 0.6/1.2/2.0px down at black alpha 26/16/8 of 255), enough to read as paper stuck on, never a hard offset.

### Named Rules
**The Only Tape Lifts Rule.** Shadows belong to tape strips and live/done step tapes. Cases, notices and buttons stay flat.

## Shapes

Cases and notices have gently rounded corners (6px) with a 1px edge. Buttons are square-cornered flat Windows buttons. Tape is a rectangle with both short ends torn in a zigzag (tear depth about 1.5-2.7px), each strip seeded from its text so every label is torn and tilted a little differently (between -0.5 and -1.2 degrees; the lid tapes are -1.2 and +1.0). To-come steps are a dashed 1.5px rectangle; a failed step is a solid red one. The window icon is a case-black rounded square with a strip of yellow tape.

## Components

### Buttons
Native, flat and calm; colour does the ranking.
- **Shape:** square corners (0px), FlatStyle, hand cursor.
- **Primary:** gaffer yellow, case-black Bahnschrift SemiBold 13pt caps, no border. Heights by context: 58px full width (Install), 44px (Remove patch / Put stock file back), 46px (Close).
- **Hover / Press:** gaffer-yellow-hover, then gaffer-yellow-down. Disabled: off grey.
- **Secondary:** case white, 1px button-line border, Segoe UI Semibold 10pt, case-black text; hover button-hover, press button-down. Disabled: ground fill and off border. Revert, "I have closed Camera Setup", Back to start, and Install when it is demoted.
- **Focus:** the native Windows focus cue; keyboard operable throughout.

### Cases / Containers
- **Corner Style:** 6px.
- **Background:** case white on the work ground.
- **Border:** 1px hairline.
- **Label:** black tape at the top-left.
- **Rows:** muted caption (Small) over a Body Strong value; ok values get a green tick, faults go red, warnings stay case-black.

### Notice
A white case whose edge colour carries its kind: warn = case black, ok = verified green, bad = fault red. Black tape title, Body text, and at most one primary fix button. It replaces the cases row; it never stacks with it.

### Tape Label (signature)
Hand-torn paper tape: black tape (case-black fill, label-tape text) labels cases, notices and the big case; white tape (label-tape fill, case-black text) carries the product name and version on the lid. Padding 4px by 10px.

### Step Track (signature)
Three equal tapes, always "1 ADD PATCH / 2 FLASH CAMERA / 3 REMOVE PATCH" with a Small sub-line naming who does it and how long ("you, 6 of about 15 min"). States: to come = dashed outline, muted text; now = yellow tape; done = white tape with a green tick; fail = red outline, red text. Steps 1 and 3 are the installer's, step 2 is the user's.

### Lid
Case-black band, 112px: white tape name at left, version tape at right, unofficial line in lid grey underneath.

## Do's and Don'ts

### Do:
- **Do** keep everything inside one PowerShell script: WinForms and System.Drawing only, no extra files, fonts, images or downloads.
- **Do** use Bahnschrift SemiBold Condensed caps for tape labels and Segoe UI for body text, with Segoe UI Semibold as the fallback.
- **Do** give each view exactly one gaffer-yellow element.
- **Do** draw notices as white cases with a coloured edge (warn = case black, ok = verified green, bad = fault red) that replace the cases row.
- **Do** keep the step track on every view and label steps 1 and 3 as the installer's and step 2 as the user's.
- **Do** write layout in 96-dpi logical pixels through the DPI scaler and fonts in points.
- **Do** show what happens to THIS PC and to the CAMERA in separate places.

### Don't:
- **Don't** use yellow for a warning, a status or decoration.
- **Don't** put tape on buttons or other controls; tape is for labels.
- **Don't** show a notice and the two cases at the same time.
- **Don't** add shadows to cases, notices or buttons, or hard offset shadows anywhere.
- **Don't** use green for anything not verified, or red for anything that is not a fault.
- **Don't** use Blackmagic logos or trade dress.
