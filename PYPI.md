# SlantUI

SlantUI is a Python library that gives a desktop application its whole window:
a frameless Qt window with an HTML page inside, an oblique title bar, a rail of
steps, a work area, a side panel and a widget set. The same window is
available to WPF applications written in PowerShell.

It took a long time to get right, and it is a library so that the next
application does not start by copying files out of the last one.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/tour/gold-dark-2.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/tour/gold-light-2.png" width="1240" alt="A window built on SlantUI: the oblique band across the top, a rail of four steps, a drawing on the stage and a side panel of controls">
</picture>

*`examples/tour`, a window built on SlantUI and nothing else. The shape on the
stage is the title bar's profile drawn large, by the same function that cuts
the band above it.*

## What is in it

- A frameless Qt window that, on Windows, still animates, snaps and casts a
  shadow like a native one.
- Five stylesheets and six scripts for the page: title bar, layout, widgets,
  icons and sounds.
- A token system: thirty one roles, eight palettes, and a function that builds
  a palette from five colours.
- A contrast audit, run by the tests, that fails on a single pair below the
  floor.
- The same design for WPF and Unity's UI Toolkit, or as plain JSON.

The library is early and already in use: applications run on it today, as
pages in a Qt window and as WPF windows written in PowerShell.

## Install

```bash
pip install "slantui[shell]"
```

The `shell` extra is PyQt6 with QtWebEngine. Without it `slantui.tokens` still
works with nothing else installed, which is all a build step that only wants
the palettes needs.

[Starting an application](https://github.com/federicosalerno-phd/SlantUI/blob/main/docs/getting-started.md) then builds a window from
an empty folder.

## Documentation

| | |
|---|---|
| [Starting an application](https://github.com/federicosalerno-phd/SlantUI/blob/main/docs/getting-started.md) | The four files, the markup the window needs, and the two calls that make it a window. |
| [The roles](https://github.com/federicosalerno-phd/SlantUI/blob/main/docs/roles.md) | The thirty one names a stylesheet may use, one by one, and the contrast contract behind them. |
| [Palettes](https://github.com/federicosalerno-phd/SlantUI/blob/main/docs/palettes.md) | The eight that ship, how to switch them, and how to build one from five colours. |
| [The window](https://github.com/federicosalerno-phd/SlantUI/blob/main/docs/window.md) | What it does on Windows, why a frameless window still carries a frame, and the loading screen. |
| [The scripts](https://github.com/federicosalerno-phd/SlantUI/blob/main/docs/scripts.md) | The six scripts a page loads, icons by name, and the few sounds a window makes. |
| [Outside a browser](https://github.com/federicosalerno-phd/SlantUI/blob/main/docs/beyond-the-browser.md) | The same design in WPF, in Unity, or as plain data. |
| [The examples](https://github.com/federicosalerno-phd/SlantUI/blob/main/examples/README.md) | The tour taken apart. |

## The window

Four parts. Each picture is cut out of a running window.

### The band

<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/titlebar.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/titlebar.png" width="1240" alt="The oblique band, with the logo and the name on the left, the credit line in the middle and the three window buttons on the right">
</picture>

- One shape across the whole width: 44 px deep under the name, 38 px of
  slope, then 28 px to the right edge. The slope starts where the name ends,
  whatever the name is.
- The credit line the licence asks for sits in the middle.
- Under the band is a real Windows frame, so the window animates, snaps and
  casts a shadow, and no system caption is drawn.
- `setBrandAction()` turns the mark into a button back to wherever the
  application starts: a round disc that takes the accent under the pointer.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/titlebar-mark.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/titlebar-mark.png" width="276" alt="The mark on the band inside a round disc in the accent tint, with the mark itself turned accent: how it looks under the pointer">
</picture>

### The rail

<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/steps.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/steps.png" width="1240" alt="The step rail: four numbered steps on the left, an About button and a status pill on the right">
</picture>

- The steps of the job on the left, the application's own buttons on the
  right.
- The current step is an accent pill, a finished one keeps its number in the
  accent, and one not reached yet fades.
- Every tab has the same width and the status pill is always 150 px, so
  nothing moves when a label or the status changes.

### The toolbar

<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/toolbar.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/toolbar.png" width="996" alt="The strip of small controls over the stage, a line of hint text in the middle, the name of what is open on the right">
</picture>

- Small controls over the work area, a hint in the middle, the name of the
  open file on the right.
- `fitOneLine()` shortens a name that does not fit and keeps the extension.

### The panel

<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/panel.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/panel.png" width="244" alt="The side panel: a title and a subtitle, a list of palettes, a paragraph, and two rows of buttons at the bottom">
</picture>

- A header that names the step, a body that scrolls, a footer that does not.
- The footer buttons sit in the same place on every step.

The four parts are the classes `.titlebar`, `.topbar`, `.toolbar` and `.rp`,
not ids, so a page keeps its own ids. [The window](https://github.com/federicosalerno-phd/SlantUI/blob/main/docs/window.md) has the
rest.

## The widget set

One of each, in the default palette or its light twin, following your GitHub
theme. They come from the catalogue in `docs/gallery.html`, and the tests fail
if a widget is missing from it.

<table>
<tr>
<th align="center">Buttons</th>
<th align="center">Buttons filling the width</th>
</tr>
<tr>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/buttons.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/buttons.png" width="235" alt="A gold primary button, a plain one, and a destructive one in red">
</picture>
</td>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/buttons-wide.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/buttons-wide.png" width="284" alt="A wide primary button over a Back and a Next">
</picture>
</td>
</tr>
<tr>
<th align="center">The window buttons</th>
<th align="center">Toolbar buttons</th>
</tr>
<tr>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/window-buttons.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/window-buttons.png" width="253" alt="Minimise, maximise and close, and a note saying the close button turns red under the pointer">
</picture>
</td>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/toolbar-buttons.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/toolbar-buttons.png" width="243" alt="Four small square buttons: one plain, one on, one destructive, one with nothing to act on, and a line of hint text">
</picture>
</td>
</tr>
<tr>
<th align="center">A text field</th>
<th align="center">A number field, with its own stepper</th>
</tr>
<tr>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/input.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/input.png" width="284" alt="A text field with a unit beside it">
</picture>
</td>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/number.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/number.png" width="284" alt="A number field with an up and a down arrow inside it">
</picture>
</td>
</tr>
<tr>
<th align="center">A dropdown, open</th>
<th align="center">Sliders</th>
</tr>
<tr>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/dropdown-open.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/dropdown-open.png" width="362" alt="A dropdown with its popup open and one option selected">
</picture>
</td>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/sliders.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/sliders.png" width="284" alt="Three sliders with their names and values">
</picture>
</td>
</tr>
<tr>
<th align="center">A list to choose from</th>
<th align="center">Chips</th>
</tr>
<tr>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/chooser.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/chooser.png" width="284" alt="Three rows with badges, the first one selected, the last one off">
</picture>
</td>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/chips.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/chips.png" width="263" alt="A plain chip, an accent chip and an error chip">
</picture>
</td>
</tr>
<tr>
<th align="center">Metric rows</th>
<th align="center">Key and value rows</th>
</tr>
<tr>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/metrics.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/metrics.png" width="284" alt="Two groups of measurements, each under a coloured dot, one row marked">
</picture>
</td>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/rows.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/rows.png" width="284" alt="Three filled rows, a name on the left and a value on the right">
</picture>
</td>
</tr>
<tr>
<th align="center">A card</th>
<th align="center">Words in a status colour</th>
</tr>
<tr>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/card.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/card.png" width="284" alt="A card holding a sentence and a chip">
</picture>
</td>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/status-words.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/status-words.png" width="284" alt="A sentence with the words passed, close and short in green, amber and red">
</picture>
</td>
</tr>
<tr>
<th align="center">A note on the stage</th>
<th align="center">The steps, in their three states</th>
</tr>
<tr>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/stage-chrome.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/stage-chrome.png" width="284" alt="A note in the corner of the stage and a zoom pill">
</picture>
</td>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/tabs.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/tabs.png" width="346" alt="A step that is done, the step you are on, and one not reached">
</picture>
</td>
</tr>
<tr>
<th align="center">The status pill, in five</th>
<th align="center">A line at the bottom, and then gone</th>
</tr>
<tr>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/status-pill.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/status-pill.png" width="474" alt="Ready, Done, Cancelled, Failed and Working, each with its own dot">
</picture>
</td>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/toast.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/toast.png" width="240" alt="A toast over the page">
</picture>
</td>
</tr>
<tr>
<th align="center">The drop zone</th>
<th align="center">A job with a percentage</th>
</tr>
<tr>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/drop-zone.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/drop-zone.png" width="448" alt="A large card asking for a file to be dropped on it">
</picture>
</td>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/progress.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/progress.png" width="308" alt="A card with 62 per cent on it and a progress bar under the number">
</picture>
</td>
</tr>
<tr>
<th align="center">Work with no percentage</th>
<th align="center">Callouts</th>
</tr>
<tr>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/spinner.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/spinner.png" width="306" alt="A card with a turning ring on it">
</picture>
</td>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/callouts.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/callouts.png" width="284" alt="A plain note and three on a tint: one in the accent, one in amber, one in red">
</picture>
</td>
</tr>
<tr>
<th align="center">Asking for more</th>
<th align="center">A sheet</th>
</tr>
<tr>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/more.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/more.png" width="91" alt="Two panel rows, each with a small round question mark beside the label; the second one is lit in the accent because its sheet is the one open">
</picture>
</td>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/sheet.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/sheet.png" width="528" alt="A panel over the page: a title, a close button, and under them what the control does, how it is used, and the keys that drive it">
</picture>
</td>
</tr>
<tr>
<th align="center">A section that opens</th>
<th align="center">A start page</th>
</tr>
<tr>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/fold.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/fold.png" width="284" alt="Two section heads with a chevron at the end: the first closed, the second open over a switch and a slider">
</picture>
</td>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/start.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/start.png" width="594" alt="Four large choices, each a sign, a name and a line, the last one switched off, and under them three cells, each a coloured dot, a label and a value">
</picture>
</td>
</tr>
</table>

## Colour

- A palette holds thirty one concrete values.
- A role is the name a component may use. No stylesheet names a colour, so one
  component file works on a dark palette and on a light one.

```
surface-0..3   control control-hover control-active   text-1..4
accent accent-hover accent-active on-accent accent-text
accent-surface accent-surface-hover
ok warn err on-status ok-text warn-text err-text
err-surface err-surface-hover
scrim shadow overlay
```

Eight palettes ship: Gold Dark (the default), Gold Light, four accent variants
of the default, Slate Light and High Contrast. The same three buttons in each:

<table>
<tr>
<th align="center">Gold Dark</th>
<th align="center">Gold Light</th>
</tr>
<tr>
<td align="center" valign="middle">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/buttons.png" width="235" alt="The three buttons on Gold Dark">
</td>
<td align="center" valign="middle">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/buttons.png" width="235" alt="The three buttons on Gold Light">
</td>
</tr>
<tr>
<th align="center">Teal Dark</th>
<th align="center">Blue Dark</th>
</tr>
<tr>
<td align="center" valign="middle">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/teal-dark/buttons.png" width="235" alt="The three buttons on Teal Dark">
</td>
<td align="center" valign="middle">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/blue-dark/buttons.png" width="235" alt="The three buttons on Blue Dark">
</td>
</tr>
<tr>
<th align="center">Purple Dark</th>
<th align="center">Green Dark</th>
</tr>
<tr>
<td align="center" valign="middle">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/purple-dark/buttons.png" width="235" alt="The three buttons on Purple Dark">
</td>
<td align="center" valign="middle">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/green-dark/buttons.png" width="235" alt="The three buttons on Green Dark">
</td>
</tr>
<tr>
<th align="center">Slate Light</th>
<th align="center">High Contrast</th>
</tr>
<tr>
<td align="center" valign="middle">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/slate-light/buttons.png" width="235" alt="The three buttons on Slate Light">
</td>
<td align="center" valign="middle">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/high-contrast/buttons.png" width="235" alt="The three buttons on High Contrast">
</td>
</tr>
</table>

A page switches palette with one attribute, and the window behind it follows:

```html
<html data-palette="slate-light">
```

The window at the top of this page in the other six palettes, with the same
markup and nothing edited:

<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/tour/teal-dark-2.png" width="1240" alt="The example window on Teal Dark, a dark palette with a teal accent">

*Teal Dark.*

<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/tour/blue-dark-2.png" width="1240" alt="The example window on Blue Dark, a dark palette with a blue accent">

*Blue Dark.*

<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/tour/purple-dark-2.png" width="1240" alt="The example window on Purple Dark, a dark palette with a violet accent">

*Purple Dark.*

<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/tour/green-dark-2.png" width="1240" alt="The example window on Green Dark, a dark palette with a green accent">

*Green Dark.*

<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/tour/slate-light-2.png" width="1240" alt="The example window on Slate Light, a light palette with a blue accent">

*Slate Light.*

<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/tour/high-contrast-2.png" width="1240" alt="The example window on High Contrast, black with a yellow accent">

*High Contrast.*

```bash
python -m slantui.tokens list
python -m slantui.tokens css gold-dark        # a :root block
python -m slantui.tokens css                  # all eight, switchable
python -m slantui.tokens roles                # the vocabulary and the floors
python -m slantui.tokens audit                # exits 1 on a single shortfall
```

A new palette from five colours:

```python
from slantui.tokens import derive

p = derive(base="#0D0D0F", accent="#F5C542", text="#E6E6EC",
           ok="#57B26A", err="#B0524A", name="My App", slug="my-app")
```

Every text colour is solved against the contrast function the audit uses, so
a derived palette passes the audit by construction. [Palettes](https://github.com/federicosalerno-phd/SlantUI/blob/main/docs/palettes.md)
has the rest.

### Contrast

Every text role is measured against every surface role of every palette: 110
pairs per palette and 880 in total, and the test suite fails on one shortfall.

| Tier | Roles | Floor |
|------|-------|-------|
| body | `text-1` `text-2` `text-3` and the four hue foregrounds | 4.5:1 |
| minor | `text-4`, which is barred from carrying a sentence | 3.0:1 |
| on-fill | `on-accent` on the accent fills, `on-status` on the status fills | 4.5:1 |

The floors were fixed before any palette was written. Three of the colours
this design started with failed them, and the colours moved.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/labels.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/labels.png" width="273" alt="A small label in text-4 over a sentence in text-3">
</picture>

*`text-4` labels a block and never carries a sentence.*

## Stylesheets and scripts

Five stylesheets, loaded in this order:

```
palettes.css     the eight palettes, one :root block each, written by the Python
metrics.css      radii, type, the geometry of the band, the rail and the side panel
base.css         reset, document defaults, focus ring, scrollbars, helpers
layout.css       the shell: title bar, step rail, work area, side panel
components.css   the widgets
```

```python
from slantui import css, js

css.STYLESHEETS, js.SCRIPTS     # the files in load order; each has path() and bundle()
```

- The hand written stylesheets use only `var(--role)` and `var(--metric)`. The
  tests fail on a hex value, an `rgb()`, an id selector or a solid border.
- A control is told apart by its fill. There are no outlines.
- Six classic scripts draw the band, the widgets, the icons and the sounds.
  Icons are asked for by name and sounds by what they mean:

```javascript
setIcon(btn, 'undo');
initSounds({ hints: { on: 'Sounds on', off: 'Sounds off' } });
playSound('confirm');
```

[The scripts](https://github.com/federicosalerno-phd/SlantUI/blob/main/docs/scripts.md) has the list and both in full.

## Shell

The Python side: the window, and the object the page talks to.

```python
import sys
from slantui.shell import Application, Bridge, Window, pyqtSignal, pyqtSlot

class Backend(Bridge):
    hello = pyqtSignal(str)

    @pyqtSlot(str, result=str)
    def greet(self, name):
        return "hello " + name

app = Application("My App", app_id="Me.MyApp")
win = Window("ui/index.html", bridge=Backend(), title="My App")
win.show()
sys.exit(app.run())
```

- `Application` sets up what Qt needs before it starts: the taskbar identity,
  the Chromium flags, the high DPI policy and WebEngine.
- `Window` holds the page in one `WebEngineView` and gives it a real Windows
  frame, so it animates and snaps like a native window.
- `Bridge` carries the slots and signals the title bar uses. Subclass it and
  add your own.
- The page loads `qrc:///qtwebchannel/qwebchannel.js` before `bridge.js` and
  calls `Bridge.init()` and `initTitlebar()`.
- Until the page has drawn its band, the window draws the same band itself,
  so the title bar is there from the first frame.
- PyQt5 works as a fallback. `SLANTUI_SOFTWARE_RENDER=1` draws through
  software, for a machine with a broken driver.

The loading screen is one object too:

```python
from slantui.shell import Splash

splash = Splash(window=win, logo="brand.svg", text="starting", busy=True)
splash.show()
win.show()
...
splash.set_progress(0.4, "reading the folders")
...
splash.hide()
```

It covers the application's own window under the band, which stays usable
while it loads. [The window](https://github.com/federicosalerno-phd/SlantUI/blob/main/docs/window.md) explains the frame, maximising,
the first frame and the loading screen.

## Example

```bash
.venv\Scripts\python examples\tour\main.py
```

The window at the top of this page: four steps, a drawing on the stage, a side
panel with one of every widget, a switcher across all eight palettes, and a
backend with four slots and two signals.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/tour/gold-dark-4.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/tour/gold-light-4.png" width="1240" alt="The example on its last step: the panel holding metric rows, the versions the window is running on, and a paragraph with three words in status colours">
</picture>

See [examples/README.md](https://github.com/federicosalerno-phd/SlantUI/blob/main/examples/README.md).

### Moving an existing application

The tour was written for the library, so it proves less than it seems. The
real test was moving an application written before the library onto it:

- One commit: 257 lines in, 1731 lines out, eight files deleted (its Qt shim,
  its QML shell, three of its five stylesheets and three of its scripts).
- Not one line of `slantui/` was edited to make it fit.
- Of the 124 classes its markup uses, the library lacked only its own screens
  and two states of its own navigation.

## Gallery

```bash
.venv\Scripts\python docs\capture.py
.venv\Scripts\python docs\splash.py
.venv\Scripts\python docs\publish.py
```

<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/window.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/window.png" width="1240" alt="The gallery window: a catalogue of the widget set in the work area, the palette list in the side panel">
</picture>

The same window a second earlier:

<picture>
<source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-dark/splash.png">
<img src="https://raw.githubusercontent.com/federicosalerno-phd/SlantUI/main/docs/img/gold-light/splash.png" width="1240" alt="The loading screen: the oblique band still sharp across the top, under it the window empty in its own surface, the brand in the middle of a ring filled to 62 per cent, a line of text and a thin bar under it">
</picture>

*The loading screen draws on a thread of its own, which no screenshot of the
window contains, so `docs/splash.py` puts this picture together from two that
can be taken.*

- `docs/capture.py` opens `docs/gallery.html` and saves every cell in every
  palette: forty nine shots, eight palettes, and the four parts of the shell.
- There is no screenshot tool. The window renders the page and the page says
  which rectangle to keep, so every picture is the real widget, with real
  transparency around its corners.
- A full run is 334 files and twenty four megabytes, ignored by git.
  `docs/publish.py` copies into `docs/img/` only the pictures a page shows.

See [docs/README.md](https://github.com/federicosalerno-phd/SlantUI/blob/main/docs/README.md).

## Outside a browser

Two of the applications on this look are WPF windows written in PowerShell.
The window is one call and the loading screen another:

```powershell
Import-Module .\SlantUI.psm1
$chrome = Install-SlantWindow -Window $window -Bold 'My' -Name ' App'

$splash = Show-SlantSplash -Chrome $chrome -Logo .\brand.svg -Text 'starting'
$splash.SetProgress(0.4, 'reading the folders')
$splash.Hide()
```

- `Install-SlantWindow` takes the Windows frame off, adds the band, the
  buttons and the resize edges, and answers the same Win32 messages as the Qt
  side.
- The WPF loading screen goes further than the Qt one. It draws on a thread of
  its own, its bar fills with the ring, its pace follows the expected load
  time (`-ExpectedMs`), and a vector brand can move (`-Motion`).
- `Add-SlantHover` and `New-SlantPicker` are the shared hover and the
  dropdown.

The design is also written out for toolkits that cannot read a stylesheet:

```bash
python -m slantui.tokens json                 the whole design as data
python -m slantui.tokens xaml gold-dark       a WPF ResourceDictionary
python -m slantui.tokens ps1                  a PowerShell data file
python -m slantui.tokens uss                  Unity's UI Toolkit
```

The band's profile (six points, two rounded corners) is built in Python,
JavaScript and PowerShell, and the tests compare all three on the same
windows. [Outside a browser](https://github.com/federicosalerno-phd/SlantUI/blob/main/docs/beyond-the-browser.md) has the WPF window in
full and the recipe for drawing the band in any other toolkit.

## Working on the library

```bash
pip install -e ".[shell,dev]"
python -m pytest tests -q
```

- The `dev` extra adds pytest and `mini-racer`, which is V8 as a wheel.
  Without it the script tests skip and everything else still runs.
- Three test files open a real window for a few seconds and check it from the
  outside. They run only when asked:

```bash
SLANTUI_SHOW_WINDOW=1 python -m pytest tests -q
```

## Licence

MIT, with one extra condition: the credit line SlantUI draws in the title bar
stays on screen. Everything else about your application is yours. See
[LICENSE](https://github.com/federicosalerno-phd/SlantUI/blob/main/LICENSE), which takes half a minute to read.
