# The roles

A palette holds thirty one concrete colours. A component may only name roles,
never colours, so one set of component rules is correct on a dark palette and
on a light one.

```css
.my-card { background: var(--surface-3); color: var(--text-2); }
```

A role name says what the colour is for, never what it is or which way the
lightness goes. `surface-3` is the most raised surface. It is lighter than the
page on a dark palette and can be either on a light one. A component that asks
for it is right on all eight palettes.

Names like `--panel2` and `--panel3` encode "raised means lighter", which is
only true in the dark, so the library has none.

The list comes from `slantui/tokens/roles.py`, and
`python -m slantui.tokens roles` prints it with the contrast tiers.

## Two rules that come before the list

**Fills, never outlines.**

- A control is told apart from what is behind it by being another surface,
  and its states are fills too.
- There is no border or divider role. The test suite fails on a solid border
  in the library stylesheets.
- The steps between the four surfaces and the three control roles are the
  only edges.

**A role is the whole vocabulary.**

- In `base.css`, `layout.css` and `components.css`, the test suite fails on a
  hex value, an `rgb()`, or a custom property that is neither a role nor a
  metric.
- Hold your own sheet to the same rule by hand. A hex value is correct on the
  palette you had open and wrong on the other seven.

## Surfaces

Four planes, by how far forward they sit. They get lighter as they rise, on
both schemes.

| Role | What it is | Where it is drawn |
|---|---|---|
| `surface-0` | The window backdrop, the plane everything sits on | `html`, `body`, `.stage` |
| `surface-1` | Bands fixed to the window edge | `.titlebar`, `.topbar`, `.rp` |
| `surface-2` | Strips and toolbars inside the work area | `.toolbar`, `.stpill`, `.stcell` |
| `surface-3` | The most raised plane | `.card`, `.combopop`, `.input`, `.rp-hd`, `.rp-foot`, `.fold-hd` |

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/panel.png">
<img src="img/gold-light/panel.png" width="244" alt="The side panel: a header and a footer a step lighter than the panel itself, controls in between, and no dividing line anywhere">
</picture>

*The side panel is `surface-1`, its header and footer `surface-3`, its
controls `control`. There is no line between any of them.*

## Controls

Three fills for one control: at rest, under the pointer and pressed. Controls
move away from the page, so they are lighter on a dark palette and darker on a
light one.

| Role | What it is | Where it is drawn |
|---|---|---|
| `control` | The resting fill of a secondary control | `.btn-2`, `.choice`, `.wbtn`, the slider track, the scrollbar thumb, `.tbar-band` |
| `control-hover` | The same control under the pointer | `.btn-2:hover`, `.choice:hover`, `.combo:hover`, `.wbtn:hover` |
| `control-active` | The same control while it is pressed | `.btn-2:active` |

The band behind the title bar is `control`, not a surface, because it is the
one piece of chrome meant to be grabbed.

## Text

Four shades, brightest to faintest, solved as a ladder against the contrast
function. The gap between two of them is the same on every palette.

| Role | What it is | Where it is drawn |
|---|---|---|
| `text-1` | Values, titles, the label on a hovered button | `.rp-title`, `.tbar-name b`, `.btn-2:hover` |
| `text-2` | Body copy, the label on a resting button | `.btn-2`, `.combo`, `.mitem-name` |
| `text-3` | Captions, row labels, units, hints | `.rp-sub`, `.note`, `.stpill`, `.tab.done` |
| `text-4` | The faintest allowed. Never a sentence | `.sec-lbl`, `.tbar-credit`, `.tab`, and every `:disabled` label |

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/labels.png">
<img src="img/gold-light/labels.png" width="273" alt="A small uppercase label in text-4 above a sentence in text-3">
</picture>

*`text-4` is the one role held to the lower contrast floor, so it labels a
block and never carries a sentence. A paragraph in `text-4` is the one way to
fail the audit with a palette that passes.*

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/buttons-off.png">
<img src="img/gold-light/buttons-off.png" width="284" alt="Two buttons disabled, the fills flattened and the labels in the faintest text, then one that stays pressed in the accent tint, and the small size">
</picture>

*Disabled is `text-4` on a flattened fill, for every kind of button. There is
no disabled role.*

## Accent

The colour of the action that moves the workflow forward. Seven roles,
because an accent is a fill, a text colour and a tint, and on a light palette
those are three different colours.

| Role | What it is | Where it is drawn |
|---|---|---|
| `accent` | The fill of the primary action | `.btn-primary`, the slider thumb, the index of a jog, the active step's number |
| `accent-hover` | The accent fill under the pointer | `.btn-primary:hover` |
| `accent-active` | The accent fill while pressed | `.btn-primary:active`, the progress fill |
| `on-accent` | Text and glyphs on an accent fill | the label of `.btn-primary`, `::selection` |
| `accent-text` | The accent as a text colour, and the focus ring | `.tab.active`, `.input:focus`, `:focus-visible` |
| `accent-surface` | A surface tinted toward the accent | the active tab, the selected row, the item a carousel shows, `.chip-accent`, `.callout-accent` |
| `accent-surface-hover` | The same tint under the pointer | the selected row hovered, the item a carousel shows the moment it comes in |

`accent-text` exists because a fill and a label are solved against different
things. On a light palette the fill stays the bright hue and the text is a
darker shade of it, or accent text would be unreadable on white.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/tabs.png">
<img src="img/gold-light/tabs.png" width="346" alt="Three steps: one done with a tinted number, the one you are on with a tinted background and accent text, and one not reached in the faintest text">
</picture>

## Status

Three states and ten roles. A status is a filled indicator in one place, a
word in another and a tinted note in a third.

| Role | What it is | Where it is drawn |
|---|---|---|
| `ok` | A filled indicator that something succeeded | the dot on the status pill |
| `warn` | A filled indicator that something needs attention | the same dot |
| `err` | A filled indicator that something failed | the same dot, `.wbtn-close:hover` |
| `on-status` | Text and glyphs on an `ok`, `warn` or `err` fill | the close button's glyph |
| `ok-text` | Success as a text colour, no fill behind it | `.text-ok` |
| `warn-text` | A warning as a text colour | `.text-warn`, `.chip-warn` |
| `err-text` | A failure as a text colour | `.text-err`, `.btn-danger`, `.chip-err` |
| `warn-surface` | A surface tinted toward `warn` | `.chip-warn`, `.callout-warn` |
| `err-surface` | A surface tinted toward `err` | `.btn-danger`, `.chip-err`, `.callout-err` |
| `err-surface-hover` | The same tint under the pointer | `.btn-danger:hover` |

Fill and text are separate roles:

- `ok`, `warn` and `err` are always a deep colour with a light label, on every
  palette. They read as one family, and one `on-status` serves all three.
- `ok-text`, `warn-text` and `err-text` are the lighter, more saturated
  version of each hue, for words and signs in a status colour: a red icon
  button, the label of `.btn-danger`, a chip. The six pixel dot on the status
  pill is a fill and uses `ok`, `warn` and `err`.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/status-words.png">
<img src="img/gold-light/status-words.png" width="284" alt="A sentence with the words passed, close and short coloured green, amber and red">
</picture>

*`ok-text`, `warn-text` and `err-text`, in a sentence, with no fill under
them.*

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/callouts.png">
<img src="img/gold-light/callouts.png" width="284" alt="A plain note and three on a tint: one in the accent, one in amber, one in red">
</picture>

*`accent-surface`, `warn-surface` and `err-surface`, as the three callouts.
They sit at one lightness so they read as one family. `warn-surface` is
`err-surface` turned to amber in OKLCH. Mixed toward the `warn` fill it would
land a good deal darker, because a deepened amber is darker than a deepened
red at the same strength.*

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/status-pill.png">
<img src="img/gold-light/status-pill.png" width="474" alt="The status pill in five states: Ready, Done, Cancelled, Failed and Working, each with its own coloured dot">
</picture>

## Depth

The three that carry an alpha, because what is under them is not known.

| Role | What it is | Where it is drawn |
|---|---|---|
| `scrim` | Covers the work area while the application is busy | `.scrim` |
| `shadow` | The colour a popup casts, inside a `box-shadow` | `.combopop` |
| `overlay` | A plate over content of an unknown colour | the label over the stage, the zoom pill |

The auditor also checks two alphas. `scrim` needs at least 0.60, so it dims.
`shadow` needs at most 0.95, so it is not an opaque rectangle.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/dropdown-open.png">
<img src="img/gold-light/dropdown-open.png" width="362" alt="A dropdown with its popup open, the popup casting a soft shadow onto the page under it">
</picture>

*`shadow`, cast by the popup, as the window drew it. It fades into this page,
because the picture has no background of its own.*

## Core and extended

Twenty one of the thirty one are the core vocabulary. The other ten cover what
the core cannot express, and each was added for a real widget:

```
accent-text  accent-surface  accent-surface-hover
on-status  ok-text  warn-text  err-text
warn-surface  err-surface  err-surface-hover
```

`warn-surface` is the newest, and gave the third status its tinted surface. It
is the caution fill under a note that stops the reader before they go on.

## The contrast contract

Every text role is measured against every surface it is allowed to land on, on
every palette. That is 110 pairs per palette and 880 in total, and the test
suite fails on one shortfall.

| Tier | Roles | Floor |
|---|---|---|
| body | `text-1` `text-2` `text-3` and the four hue foregrounds | 4.5:1 |
| minor | `text-4`, which is barred from carrying a sentence | 3.0:1 |
| on-fill | `on-accent` on the accent fills, `on-status` on the status fills | 4.5:1 |

The floors were fixed before any palette was written, so no palette is a
reason to lower one. Three of the colours this design first shipped with fell
short, and were changed.

```bash
python -m slantui.tokens audit                 # every palette, exits 1 on a shortfall
python -m slantui.tokens audit gold-dark -v    # one palette, passes included
```

Text is drawn on `overlay`, so it is measured too. It carries an alpha, so the
auditor composites it over black and over white and scores the worse.

## Reading the roles back in a page

A canvas, a WebGL material or an SVG generated in JavaScript needs the value,
not the name. `theme.js` reads the values off `:root`:

```javascript
Theme.read();                        // all thirty one, keyed by role name
Theme.get('surface-0');              // one value, as of the last read
Theme.read(['tbar-h', 'accent']);    // a metric and a role, in one call
```

- Names go in without the leading dashes.
- `get` only knows a name something has read.
- `Theme.setPalette(slug)` switches palette and reads every name again.

Metrics are read the same way. That is how [the window](window.md) and
`examples/tour` draw the title bar's profile on the stage.

## What to read next

- [Palettes](palettes.md): the eight that ship, and how to fill these roles
  with your own colours.
- [Starting an application](getting-started.md), if you got here first.
- [Outside a browser](beyond-the-browser.md), for the same roles in WPF, in
  Unity or as plain data.
