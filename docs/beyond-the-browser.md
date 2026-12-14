# The design outside a browser

SlantUI draws its windows with a page inside a Qt shell. The same look is
also wanted in WPF: an installer that draws the oblique band by hand, a
PowerShell window with twenty one of these colours as hex literals.

The contrast auditor later corrected three of those values, the copies kept
the old ones, and two windows built from one palette stopped matching.

So the Python that writes the CSS writes every other target too, from one
source each for the palettes, the metrics and the band's profile.

```
python -m slantui.tokens json                 the whole design as data
python -m slantui.tokens xaml gold-dark       a WPF ResourceDictionary
python -m slantui.tokens ps1                  a PowerShell data file
python -m slantui.tokens uss                  Unity's UI Toolkit
python -m slantui.tokens band 1280 210        the band, as a path
```

None of it needs anything installed. `slantui.tokens` has no dependencies,
and a test keeps the export layer that way.

## What travels, and what does not

| | Web | WPF | Unity | Anything else |
|---|---|---|---|---|
| The thirty one roles | yes | yes | yes | yes, through `json` |
| The metrics | yes | yes | lengths only | yes |
| The band's profile | yes | yes | the numbers | the numbers, and the recipe below |
| The window's behaviour | yes | yes | no | no |
| The widget set | yes | the window buttons | no | no |

The colours, the shapes and the window travel. The widget set does not. A WPF
button is a ControlTemplate and a Unity button a UXML element, neither of
them CSS in another syntax, so each toolkit draws its own widgets from the
shared vocabulary.

The window is the exception. Its frame, band, buttons and resize edges are
behaviour, the same eight Win32 messages on both sides, so they are shared as
code. Maximise is the one difference, covered under
[the whole window](#the-whole-window).

## The band

The band is the one drawn part of the design. It spans the window unbroken:
thick under the application's name, thinning along a straight oblique, then
thin to the right edge under the window buttons.

```
0                        x1        x2                          W
+------------------------------------------------------------+  0
|                          \                                  |
|                            \_____________________________   |  --tbar-thin
|                                                            |
+--------------------------+                                 |  --tbar-h
  thick, under the name      the oblique   thin, under the buttons
```

Four numbers, all in `slantui/tokens/metrics.py`:

| Metric | Default | What |
|---|---|---|
| `tbar-h` | 44px | the thick end, on the left |
| `tbar-thin` | 28px | the thin end, on the right |
| `tbar-slant` | 38px | the horizontal run of the oblique |
| `tbar-join` | 8px | the radius the oblique's two vertices are rounded by |

- `x1` is where the application's name ends, measured from the laid out page
  and never guessed, since the shape exists to clear the name.
- `x2` is `x1 + tbar-slant`, clamped to the window's width, so a narrow
  window still has a band.

The six vertices, clockwise from the top left, are `(0, 0)`, `(W, 0)`,
`(W, thin)`, `(x2, thin)`, `(x1, height)`, `(0, height)`. The middle two are
rounded, each replaced by a quadratic whose control point is the vertex,
entered and left at `min(r, side / 2)` along each side. The cap at half a
side keeps two corners on a short edge from overlapping.

In Python:

```python
from slantui.geometry import band_path, band_shape

band_path(width=1280, brand_width=210)
band_path(width=1280, brand_width=210, shape=band_shape(height=60))
```

The output is the SVG path mini language, used unchanged by
`clip-path: path()` on the page and by `Geometry.Parse` in WPF. Python,
JavaScript and PowerShell each implement it, and `tests/test_geometry.py` and
`tests/test_wpf.py` require all three to give the same string, to the
character, on seven windows.

A fourth implementation must format the coordinates the same way:

- Round like a browser's `toFixed(2)`, to the two place number nearest the
  value the double actually holds, with ties going away from zero.
- Do not multiply by a hundred and round. `2.675` is really
  `2.67499999999999982`, the product rounds to exactly `267.5`, and the
  result is a hundredth too high.
- Use the invariant culture. On a machine set to Italian the obvious call
  writes `2,67`, and a comma breaks the path or changes its shape.

## WPF

This route serves a window that opens before Python is on the machine, as an
installer's does, and a WPF window written in PowerShell, which cannot read a
stylesheet.

Three files ship inside the package:

- `SlantUI.Tokens.psd1`, generated, with every palette, every metric and the
  band's four numbers.
- `SlantUI.psm1`, the module that reads it, and the one file in the
  repository written by hand in PowerShell.
- `SlantUI.Splash.cs`, the loading screen's drawing thread, which is
  required (see [the loading screen](#the-loading-screen)).

Applications import them from the package and never copy them, since a copy
falls behind the library. PowerShell cannot find a Python package without
starting Python, so the library writes its address once, in the user's local
data:

```
python -m slantui.wpf register      # writes %LOCALAPPDATA%\SlantUI\wpf.path
```

```powershell
$dove = "$(Get-Content "$env:LOCALAPPDATA\SlantUI\wpf.path" -Raw)".Trim()
Import-Module (Join-Path $dove 'SlantUI.psm1')
```

- Installed editable, the address is the checkout, so an edit to the module
  reaches every application at its next start.
- An application that finds the pointer missing can run the register command
  itself before giving up.
- `install()` still copies the three files to a folder, for the library's own
  tests and for builds taken to machines without the library. An application
  on a machine that has it does not call it.

```powershell
Import-Module (Join-Path $dove 'SlantUI.psm1')

$b = Get-SlantBrushes                      # the default palette, as brushes
$window.Background = $b['surface-0']
$header.Background = $b['surface-1']
$label.Foreground  = $b['text-2']
$card.CornerRadius = Get-SlantMetric 'r-md'

# the band, across a title bar 1040 wide whose name ends at 210
$path.Data = Get-SlantBandGeometry -Width 1040 -BrandWidth 210
```

| Function | What it gives back |
|---|---|
| `Get-SlantTokens` | the whole data file, read once and kept |
| `Get-SlantPaletteNames` | the eight slugs |
| `Get-SlantPalette [slug]` | one palette: `Values` in CSS hex, `Wpf` with the alpha moved |
| `Get-SlantColor role [slug]` | one role, as `#AARRGGBB` |
| `Get-SlantMetric name` | one length as a number, or a font as a family list |
| `New-SlantBrush hex` | a frozen `SolidColorBrush`, from either hex order |
| `Get-SlantBrushes [slug]` | all thirty one roles as frozen brushes, by role name |
| `ConvertTo-SlantColorRef hex` | the same colour as the integer the DWM wants |
| `Get-SlantBandPath` | the profile as a path string |
| `Get-SlantBandGeometry` | the same, as a frozen WPF `Geometry` |

Only the calls that draw load WPF, so the palettes and metrics can be read in
a PowerShell with no display.

`ConvertTo-SlantColorRef` is for `DwmSetWindowAttribute` with
`CAPTION_COLOR`, `TEXT_COLOR` or `BORDER_COLOR`, the one place Windows takes
a colour as a number. That number is a COLORREF, with the channels reversed.
In the wrong order the caption comes out in the complement of the colour
meant, and the window looks broken.

### The whole window

A WPF window can also wear the whole design and become the window the Qt
shell opens: no Windows frame, the band as the title bar, the buttons and the
eight resize edges. Unlike the Qt shell's, it maximises as a real Windows
window.

```powershell
$chrome = Install-SlantWindow -Window $window -Bold 'My' -Name ' App' -Logo $iconPath
$chrome.SetStatus('ready')
$chrome.OnMaximized = { param($on) Save-Setting 'maximised' $on }
```

`Install-SlantWindow` takes a window the application has already filled and
moves its content down one row, untouched, under the new title bar. The
layout and the icon stay.

| On `$chrome` | What it is |
|---|---|
| `Element` `Band` `Brand` `Logo` `Name` `Credit` | the parts of the bar |
| `Extras` | a slot for the application's own line or small control, next to the buttons |
| `Buttons` | `min`, `max` and `close`, by name |
| `SetName(bold, name)` `SetStatus(text)` | change what the bar says |
| `Maximize()` `Restore()` `ToggleMaximize()` `Minimize()` `Close()` | the state changes |
| `IsMaximized()` `NormalBounds()` | what to write down when the window closes |
| `OnMaximized` | a scriptblock called with true or false |
| `StateMs` | how long `Animate` takes to move the window by hand. Zero for no animation |

`NormalBounds()` returns the rectangle a restore would use, in any state. That
and the maximised flag are all an application saves to remember its window.

Four things inside are not obvious.

**The frame is real and is never laid out.** Windows animates minimise,
restore and close, and draws a shadow, only for a window with `WS_CAPTION`
and `WS_THICKFRAME`. So the window has both, and answers `WM_NCCALCSIZE`
with "the client area is the whole window" to remove the caption and the
borders again. Browsers do the same.

**Maximised is a real zoom.** Windows zooms a window with those styles by
placing its frame past the edge of the screen, eleven pixels a side at 150
per cent, which would crop that much of the page on every side. So a zoomed
window gets the work area of its screen from `WM_NCCALCSIZE`, exactly what
is visible. It is then an ordinary maximised window, animated by the
compositor from a picture of itself, and `Win+Up`, `Win+Down` and the
taskbar menu are left to Windows.

Until November 2026 the object kept maximised as its own state and moved the
window onto the work area by hand, a step per frame. The page lagged at the
old size while the frame grew, and the gap showed black or the desktop.
`Animate` remains for an application that moves its window by hand.

**The clear colour is the page's.** WPF renders on its own thread and starts
each frame by clearing the window to one colour, black by default. When the
window grows, that thread draws at the new size at once with the tree still
laid out at the old size, so the clear colour shows at the edges until the
next layout.

- `Install-SlantWindow` sets it to the window's background when that is one
  flat, opaque colour, and keeps it in step when the background changes.
- `Set-SlantWindowClear` does the same for a window the library did not
  dress.
- A background the clear colour shows through is left alone, since there the
  clear colour is part of how the window looks at rest.
- A brush on the window class would not help. WPF registers a class per
  window with the stock null brush and answers `WM_ERASEBKGND` itself,
  painting nothing.

**The window procedure is compiled.** A scriptblock used as a delegate gets
copies of anything passed by reference, so the `handled` flag an
`HwndSource` hook sets never reaches the caller and the frame stays. The
procedure is C# in the module, and passes back to PowerShell only the system
command, which needs no reference parameter.

The module writes the credit line that condition 2 of `LICENSE` asks for,
and there is no switch for it.

| Function | What it does |
|---|---|
| `Install-SlantWindow` | all of the above, on a window |
| `New-SlantTitleBar` | the bar on its own, for a window that wants to place it itself |
| `Set-SlantBrandAction` | the mark made a way home, the round disc `setBrandAction()` makes on the page; also `$chrome.SetBrandAction({ ... }, 'hint')` |
| `Set-SlantWindowFrame` | the styles and the subclass, on a bare handle |
| `Set-SlantWindowScheme` | tells Windows the palette is dark or light |
| `Set-SlantWindowTransitions` | the system's own state animation, on or off |
| `Set-SlantWindowClear` | the colour WPF clears the window to, made the page's |
| `Get-SlantWorkArea` | the work area of the window's screen, in the units WPF lays out in |
| `Get-SlantWindowStyle` `Get-SlantWindowSizes` | what a test wants to read |
| `Test-SlantWindowZoomed` | whether Windows has zoomed the window, which is what maximised is |
| `Get-SlantCreditText` | the line the licence puts in the bar |

### The loading screen

An application that must read a folder first has a few seconds with nothing
to show. Its window still opens at once, as proof that the click worked, with
this screen over its body.

```powershell
$splash = Show-SlantSplash -Chrome $chrome -Logo .\brand.svg -Text 'starting'
$splash.SetProgress(0.4, 'reading the folders')
$splash.Hide()
```

The screen is the empty window in the palette's surface colour, with the
brand inside a ring, a line of text and a thin bar.

- The page being built underneath is hidden. When it was blurred instead, it
  was drawn and blurred whole on every frame of the ring, on the render
  thread they share, and the ring dropped frames while the page filled.
- The band stays sharp and its buttons stay live, so the window can be moved
  or closed while it loads.

`Hide()` takes `--t-reveal`. The ring grows a little and fades as the empty
window fades out over the page, which appears sharp and still. The reveal
used to unblur the page and settle it from slightly larger. But a blur over a
whole page is a shader on every pixel of every frame, which held the reveal
to thirty frames a second on a 4K screen, and the scale made the whole window
dirty on every frame.

`-Veil` is for a wait in the middle of work. The page stays in sight, out of
focus under the scrim by `-Blur` pixels (by default the metric `--blur`), and
`Hide()` takes a fifth of a second.

A load that can be measured shows its progress one way:

- The ring is the measure, one arc from twelve o'clock.
- The figure under it is written by the arc's own animation, frame by frame,
  so the two always agree.
- The bar fills with the same fraction, drawn straight.

The arc keeps a pace:

- One turn lasts the expected load time, `-ExpectedMs`, which an application
  can take from how long its last start took.
- Announced steps nudge it, half again faster when it is behind them and
  half as fast when ahead.
- It slows against a soft wall near the end, so it never stops short, and
  uneven steps no longer make it race to each one and stand still.
- It never goes backwards. A step announcing less than the arc has covered
  only changes the text.

WPF drives its animations from the Dispatcher, not the composition thread, so
a window that loads on its own thread stops them all. The splash draws on a
thread of its own through a `HostVisual`, in `SlantUI.Splash.cs`, which also
explains it. The file is compiled on first use into the user's local data,
under a name stamped with the source, since a DLL another window has loaded
cannot be overwritten.

**A wait with nothing to measure.** `-Busy` drops the figure and turns the
ring instead of filling it. The bar stays, as a pulse of two crossing
lozenges, so the screen is not bare. Until 5 November 2026 a measured load
had that pulse too, repeating what the ring already showed. The first
announced step turns the ring back into a measure.

**A window this library did not dress.** `-Window` lays the screen alone over
a bare `System.Windows.Window` and whatever it holds, with no band and no
blur. It covers the seconds before there is an application to dress, from the
moment an icon is clicked.

```powershell
$splash = Show-SlantSplash -Window $window -Logo .\brand.png -Busy -Text 'starting'
$splash.Hide()
```

Shown in sequence, the two forms look like one screen. The first turns, the
second comes up turning, and the first announced step makes the ring a
measure. Both are drawn by the same code.

**The mark can move.** A vector brand is split into its top-level shapes. The
one at the middle of the frame is the hub and holds still, and the others
move along the line from the hub through their own centroids.

- `-Motion breathe` moves each part out and back, in turns.
- `-Motion pulse` moves them all in step.
- Both open out of the whole mark as the screen comes up.

`-Motion flow` is an entrance, then a loop. In six tenths of a second the
parts come in from close by, 70 ms apart, turning a little and growing, and
land with a slight overshoot, while the hub grows in and a glow comes up
behind. Then a wave lifts each part in turn every 1.8 seconds, and the whole
mark floats.

`-Motion spin` is for a mark drawn as a cube in a parallel projection: three
faces round the corner nearest the eye and a disc over that corner. The cube
is rebuilt from the drawing and turns about its vertical axis, keeping the
tilt it was drawn with, so its first frame is the mark itself.

- Only the faces turned towards the eye are drawn, in the mark's own colours,
  the two side colours alternating.
- The disc rides on the shared corner like a ball, round the ellipse the
  corners of the horizontal face run on, so the picture is the mark again
  every whole turn.
- It comes up to speed in 400 ms and turns once every 3 seconds.
- `Hide()` does not wait for it: the fade starts at once, and inside it the
  cube slows to a stop in a second, never faster than it was going and never
  back.
- A mark of any other shape gets `flow`.

`-MotionOptions` changes the numbers (`Period`, `Offset`, `Amplitude`,
`Stagger`, `Still`, `Centre`, `Arrive`, `Settle`, `Curve`, and `Direction`
for `spin`). Distances are fractions of the mark's height, so a preset fits
any mark. `Hide()` brings the parts of the other presets home before the
fade.

A window cloaked until it has drawn would play the entrance unseen, and its
first frames would show the mark whole, then gone, then coming in.
`Wait = $true` holds the entrance at its blank first frame until the window
calls `$splash.Core.MotionFromNow()` as it is uncovered, or two seconds pass.

```powershell
$splash = Show-SlantSplash -Chrome $chrome -Logo .\brand.svg -ExpectedMs 2400 `
                           -Motion flow -MotionOptions @{ Wait = $true }
```

| On the object it returns | What it does |
|---|---|
| `SetProgress(fraction, text)` | announce a step, and a line to go with it |
| `Draw(fraction)` | move the ring with no new line |
| `SetText(text)` | change the line without moving the ring |
| `SetBusy(on)` `IsBusy()` | swap the two modes, and ask which one it is in |
| `Snapshot(scale)` | what the drawing thread has on screen, as a bitmap |
| `SetExpected(ms)` | say the pace again, for a wait that learns how long it will take |
| `Hide([ms])` | the handover: the parts come home, the screen fades, the page is uncovered |
| `Core.MotionFromNow()` | let a held `flow` entrance or `spin` go, at the moment the window is uncovered |

`Snapshot` exists because a `RenderTargetBitmap` of the window leaves out
what a `HostVisual` draws. `docs/splash.py` lays the two together to make a
picture of this screen.

### Vector art, read here

A PNG logo is drawn at one size and scaled to the rest. At 68 points in the
loading screen's ring, a 1385 pixel master is scaled down by the graphics
card and the edges go soft.

```powershell
$art = New-SlantVectorImage -Path .\brand.svg
$any = Get-SlantArtSource -Path .\brand.png     # the .svg beside it, if there is one
```

The reader handles shapes, groups, transforms and inherited paint. It skips
`<use>`, gradients defined in `<defs>`, clip paths and CSS, which a design
system does not need, and stays a hundred lines long. A `d` attribute is
already the syntax `Geometry.Parse` takes, so there is no path parser.

It returns a frozen `DrawingImage`:

- A frozen Freezable is the one kind of drawing that crosses threads, so the
  splash's own thread can be given one.
- A drawing is drawn at the size it is given, so a screenshot at four times
  the scale is redrawn instead of enlarged.

`Get-SlantArtSource` reads the drawing from the file if it is an SVG, or
from an SVG of the same name beside it, and decodes a raster only when there
is no vector. A `.svg` next to the `.png` is enough for the sharp version.

### The two widgets

Two widgets ship with the module, so that applications do not each draw
their own.

`Add-SlantHover` is the hover every clickable thing in the design shares.

- The background lightens a little under the pointer, 120 ms going in and
  180 ms coming out.
- Only the background colour changes, with no border and no change of size.
- It works on a hand-built `Border` and on a templated button, where it
  animates the template's first `Border`.
- The animation sits on top of the property instead of replacing it, so on
  the way out the background returns to whatever setters and triggers say.

```powershell
Add-SlantHover $someBorder
Add-SlantHover $someButton -Amount 0.14
```

`New-SlantPicker` is the dropdown.

```powershell
$picker = New-SlantPicker -Items $items -Current 'en' -TagWidth 26 `
    -OnChange { param($code) Set-Language $code }
$bar.Children.Add($picker.Element)
```

- One click opens it, and the next click or one anywhere else closes it.
- Escape closes it and goes no further, so the view underneath stays open.
- The popup does not capture the mouse. When it did, the press on the button
  closed the popup and the release opened it again.
- The rows are built on first opening, because forty of them take time to
  draw and the window has to open fast.
- With forty rows the list stops at a set height and scrolls. The scrollbar
  is counted before the popup is placed, because a popup is a system window
  and would otherwise spill outside the window that opened it.

An entry has `Code` and `Label`, plus `Tag`, `Note`, `Dot`, `Tip` and
`Visual` when there is something to show. `Visual` is a scriptblock that
returns an element, which is how a language chooser puts a flag on each row.

| On the object it returns | What it does |
|---|---|
| `Element` | the thing to put in a layout |
| `Code()` | what is chosen now |
| `Set(code)` `SetItems(items, [code])` | change the choice, or the choices |
| `Toggle()` `Close([now])` `IsDown()` | open and shut it from code |
| `Warm()` | build the rows early, once the window has drawn |

### The ResourceDictionary

An application whose look lives in XAML can use a ResourceDictionary instead
of the module:

```
python -m slantui.tokens xaml gold-dark -o Palette.xaml
```

```xml
<Border Background="{StaticResource SlantSurface1}"
        CornerRadius="{StaticResource SlantRMdCorner}">
  <TextBlock Foreground="{StaticResource SlantText2}"
             FontFamily="{StaticResource SlantFont}"
             FontSize="{StaticResource SlantFs}"/>
</Border>
```

Three things differ from the CSS:

- The keys carry a `Slant` prefix, because the dictionary is merged into an
  application SlantUI does not own, unlike the page.
- Each role is both a brush, for a Background, and a Color, for an
  animation.
- The alpha moves from `#RRGGBBAA` in CSS to `#AARRGGBB` in WPF, in the three
  roles that carry one.

A resource is keyed once, so one dictionary holds one palette.

## Unity

Unity's UI Toolkit styles with USS, a subset of CSS with custom properties,
so the token layer crosses over almost unchanged.

- A role is a custom property, and a component reads it with `var()`.
- USS has no attribute selector, so where the page keys a palette on
  `data-palette`, a Unity project keys it on a class.

```
python -m slantui.tokens uss -o Assets/UI/slantui.uss
```

```csharp
root.AddToClassList("slant-high-contrast");
```

The fonts are left out. USS wants a font asset through `resource()` or
`url()` and ignores a family name, so the property would do nothing. The
names the design uses are in the metrics: `font`, `font-brand`,
`font-credit` and `mono`.

This target has not yet been opened in a Unity project. It is USS with the
same values as every other target, and nothing more is claimed.

## Anything else

`python -m slantui.tokens json` writes the vocabulary with the values:

- every role and its job,
- every metric and what it measures,
- every palette and its scheme,
- the band.

The same document ships in the package as `slantui/design.json`, so it can
be read on GitHub without running anything.

```json
{
  "slantui": "0.1.0",
  "default": "gold-dark",
  "roles":    [ {"name": "surface-0", "group": "surface", "purpose": "..."} ],
  "metrics":  [ {"name": "tbar-h", "group": "band", "value": "44px"} ],
  "band":     {"height": 44, "thin": 28, "slant": 38, "join": 8,
               "drop": 16, "angle": 22.8337},
  "palettes": {"gold-dark": {"scheme": "dark", "values": {"surface-0": "#0D0D0F"}}}
}
```

With it and the band recipe above, the look can be built in any other
toolkit. Two rules that make it look right are not in the file:

- Every surface is a fill, and nothing is outlined.
- Nothing is divided by a line. A panel header, its body and its footer are
  three shades of the same near black.
