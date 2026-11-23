# Palettes

A palette is thirty one colours, one for each [role](roles.md). Eight ship with
the library, and an application can switch between them at run time. A ninth
takes five values and a line of Python.

The design started as gold on near black. The two level token system makes
that one option among many.

## The eight

| Slug | Name | Scheme | What it is |
|---|---|---|---|
| `gold-dark` | Gold Dark | dark | The default. Gold on near black, and the palette the design was drawn in. |
| `gold-light` | Gold Light | light | The same gold on paper. Its surfaces and text are the ones a printed report uses. |
| `teal-dark` | Teal Dark | dark | Gold Dark with a teal accent in front. |
| `blue-dark` | Blue Dark | dark | Gold Dark with a blue accent in front. |
| `purple-dark` | Purple Dark | dark | Gold Dark with a purple accent in front. |
| `green-dark` | Green Dark | dark | Gold Dark with a green accent in front. The accent and the `ok` colour share a hue here, so read the shape and not the colour. |
| `slate-light` | Slate Light | light | Cool greys and a blue accent, for an application that should not look like the default. |
| `high-contrast` | High Contrast | dark | Pure black, pure white, saturated accents. Nothing in it is near a threshold. |

The same three buttons on each, with no rule written twice:

<table>
<tr>
<th align="center">Gold Dark</th>
<th align="center">Gold Light</th>
</tr>
<tr>
<td align="center" valign="middle">
<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/buttons.png">
<img src="img/gold-light/buttons.png" width="235" alt="The three buttons on Gold Dark">
</picture>
</td>
<td align="center" valign="middle">
<img src="img/gold-light/buttons.png" width="235" alt="The three buttons on Gold Light">
</td>
</tr>
<tr>
<th align="center">Teal Dark</th>
<th align="center">Blue Dark</th>
</tr>
<tr>
<td align="center" valign="middle">
<img src="img/teal-dark/buttons.png" width="235" alt="The three buttons on Teal Dark">
</td>
<td align="center" valign="middle">
<img src="img/blue-dark/buttons.png" width="235" alt="The three buttons on Blue Dark">
</td>
</tr>
<tr>
<th align="center">Purple Dark</th>
<th align="center">Green Dark</th>
</tr>
<tr>
<td align="center" valign="middle">
<img src="img/purple-dark/buttons.png" width="235" alt="The three buttons on Purple Dark">
</td>
<td align="center" valign="middle">
<img src="img/green-dark/buttons.png" width="235" alt="The three buttons on Green Dark">
</td>
</tr>
<tr>
<th align="center">Slate Light</th>
<th align="center">High Contrast</th>
</tr>
<tr>
<td align="center" valign="middle">
<img src="img/slate-light/buttons.png" width="235" alt="The three buttons on Slate Light">
</td>
<td align="center" valign="middle">
<img src="img/high-contrast/buttons.png" width="235" alt="The three buttons on High Contrast">
</td>
</tr>
</table>

Four are written out in full in `slantui/tokens/palettes.py`. The other four
are the default with another accent hue, built by `with_accent` from the
generator's formulas.

## Switching one

Three things have to agree: the page, the window behind it, and whatever the
page has already read.

```html
<html data-palette="slate-light">
```

That attribute is all `palettes.css` needs. At run time:

```javascript
Theme.setPalette('slate-light');   // the attribute, and every value read again
be('setPalette', 'slate-light');   // your own slot, so the window follows
```

```python
@pyqtSlot(str)
def setPalette(self, slug):
    self.window.set_palette(slug)
```

The window needs telling because the colour behind the page is the window's.
It shows while the page loads and, during a live resize, in the strip the
page has not painted yet. On the wrong palette that strip flashes the old
shade on every drag.

`set_palette` raises on a slug the library does not ship. For a window that
opens on your own palette, pass the colour instead:

```python
win = Window(UI / "index.html", background="#101014")
```

The same window on two palettes, one attribute apart:

<img src="img/tour/slate-light-2.png" width="1240" alt="The example window on Slate Light, a light palette with a blue accent">

*Slate Light.*

<img src="img/tour/high-contrast-2.png" width="1240" alt="The example window on High Contrast, black with a yellow accent">

*High Contrast.*

## A palette from five values

```python
from slantui.tokens import derive

mine = derive(base="#0D0D0F", accent="#F5C542", text="#E6E6EC",
              ok="#57B26A", err="#B0524A",
              name="My App", slug="my-app")
```

Five values carry the intent and the other twenty six follow by formula:

- **`base`** is the window backdrop and decides whether the palette is dark or
  light. The four surfaces step away from it in OKLab lightness, down instead
  of up when the base is too light to have headroom.
- **`accent`** fills the seven accent roles. The fill, the tint and the text
  shade are solved separately, so the accent stays readable on a light
  palette.
- **`text`** is the brightest text. `text-2`, `text-3` and `text-4` are solved
  down from it against the contrast targets, keeping its hue and chroma, so
  the contract sets the spacing and the seed does not.
- **`ok`** and **`err`** seed the status family. `warn` is `err` rotated to
  amber in OKLCH, and the three tinted surfaces come off the same rotation, so
  they land at one lightness.

A derived palette clears the audit by construction, because the solvers use
the auditor's contrast function.

Two decisions are baked into the formulas:

- A filled status indicator is a deep colour with a light label on every
  palette, so one `on-status` serves `ok`, `warn` and `err` and they read as
  one family. The lighter, more saturated version is the separate `ok-text`
  role.
- Controls move away from the page while surfaces rise. On a light palette,
  controls get darker and surfaces lighter.

### A variant of one you already have

```python
from slantui.tokens import PALETTES

mine = PALETTES["gold-dark"].with_accent(
    "#3FBFB0", name="Teal Dark", slug="teal-dark")
```

The seven accent roles are rebuilt and the neutrals stay put. Four of the eight
shipped palettes are this call.

### Thirty one by hand

```python
from slantui.tokens import Palette

values = {"surface-0": "#0D0D0F", "surface-1": "#101013"}   # and the other 29
mine = Palette(name="My App", slug="my-app", scheme="dark", values=values)
```

These are refused at construction instead of on screen:

- a missing role
- a name that is not a role
- a value that is not a hex colour
- an alpha on a role that may not carry one

Nothing is solved for you, so run the auditor.

`edit()` is the middle ground: a derived palette with a few values replaced,
validated again.

```python
mine = derive(...).edit(accent="#F5C542", scrim="#000000B8")
```

## Checking it

```bash
python -m slantui.tokens audit                 # every palette, every pair
python -m slantui.tokens audit gold-dark -v    # one, passes included
```

The command exits 1 when anything falls short, so it works on its own in a
hook or a CI step. For your own palette, in Python:

```python
from slantui.tokens import audit, failures, report

print(report([mine]))       # the summary, and every pair that falls short
short = failures(mine)      # the same pairs as Check records, worst first
rows = audit(mine)          # all 110, passing and failing alike
```

What to do depends on which pair failed:

- Text short against one surface: usually the surface is a control too close
  to the text it carries.
- Text short against every surface: the text is wrong, and `solve_text` will
  place it for you.
- `on-accent` short: neither black nor white clears 4.5:1 on that accent
  fill. Make the fill deeper or lighter, and leave the floor alone.

## Putting it in a page

The library's own eight are in `palettes.css`, which `css.bundle()` writes into
`slantui.css`. Your palette goes after it, in your own sheet:

```python
from slantui.tokens.css import render

(UI / "app.css").write_text(render(mine), encoding="utf-8")
```

`render(mine)` is a `:root` block.
`render(mine, selector='[data-palette="my-app"]')` is the same block keyed on
the attribute, for an application that switches between yours and the
library's.

`app.css` comes after `slantui.css` in the page's `<head>`, so your block wins
for whatever it defines.

## Taking it somewhere else

Every palette, yours included, is written out for a toolkit that cannot read a
stylesheet:

```bash
python -m slantui.tokens json                  # the whole design as data
python -m slantui.tokens xaml gold-dark        # a WPF ResourceDictionary
python -m slantui.tokens ps1                   # a PowerShell data file
python -m slantui.tokens uss                   # Unity's UI Toolkit
```

[Outside a browser](beyond-the-browser.md) covers these, with the band's
geometry, the metrics and the recipe for drawing the title bar in any other
toolkit.

## What to read next

- [The roles](roles.md), for what each of the thirty one values is for.
- [Starting an application](getting-started.md).
- [The window](window.md).
