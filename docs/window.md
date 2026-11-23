# The window

The page draws the title bar, so the window is frameless. On Windows that
loses the slide out of the taskbar, Aero Snap, the drop shadow and the rounded
corners. This page covers how the library keeps them, and the little your
application has to do.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/window.png">
<img src="img/gold-light/window.png" width="1240" alt="The window: the oblique band across the top, the step rail under it, the work area with the catalogue in it, and the side panel on the right">
</picture>

## Frameless, with a real frame

Qt's frameless window is a bare `WS_POPUP`, and Windows animates minimise,
restore, maximise and close only for windows with a real frame. Without one,
the window snapped in and out of the taskbar.

The library does what Chromium and VS Code do:

1. Keep Qt's frameless hint, so Qt lays the page out over the whole window
   with zero frame margins.
2. Give the HWND the frame styles anyway: `WS_CAPTION | WS_THICKFRAME |
   WS_MINIMIZEBOX | WS_MAXIMIZEBOX | WS_SYSMENU`.
3. Answer `WM_NCCALCSIZE` with "the client area is the whole window". That
   removes the caption and the borders and keeps the styles, and with them
   the animations, the DWM shadow and Aero Snap.

`WM_NCACTIVATE` is answered with `lParam` set to -1, the documented way to
say "do not repaint the caption", so no one pixel caption line shows on a
change of focus.

Two DWM attributes finish it: rounded corners, which a frameless window has to
ask for, and no border, where Windows 11 would draw a light hairline. Older
Windows refuse both, and nothing else depends on them.

All of it is in `slantui/shell/win32.py`, which takes the window handle as a
plain integer and does nothing off Windows.

## The window never zooms

This is the one departure from the code the look came from. Read it before
changing anything.

Maximised is a state of the `Window` class, not of the HWND. A maximised
window is a normal window, animated onto the work area, that reports itself
maximised to the page. Windows is never asked to zoom it.

The reason is the frame styles. Windows zooms a framed window with the frame
past the screen edge, eleven pixels on every side at 150 %. Here that cuts
eleven pixels of page off all four sides.

Measured attempts to move it back all failed: `WM_GETMINMAXINFO` answered
with the work area, `SetWindowPos` on the zoomed window, and dropping
`WS_THICKFRAME` first. Windows proposes the right rectangle and then places
the framed one anyway.

Up to Qt 6.11.1 this never arose, because Qt maximised a frameless window by
moving it onto the work area itself. Qt 6.11.2 (QTBUG-145092, picked back to
6.8) removed that special case and zooms a frameless window like any other.

So the window maximises itself, and covers the three ways Windows would zoom
it anyway:

- **Win+Up and the taskbar menu** arrive as `WM_SYSCOMMAND` and are routed to
  the window's own maximise, restore and minimise.
- **A drag to the top edge** zooms without asking, and the zoom is undone as
  soon as Qt reports it.
- **A drag on the band of a maximised window** first restores it under the
  cursor, as Windows does, so the window follows the pointer.

## What it animates, and what Windows animates

Windows' own state transitions scale a snapshot of the last frame over a fixed
curve, which here showed as a jump. So the window animates its own geometry
over 240 ms, laying out and drawing the content at every size in between. The
DWM transition is off only around the state change, so nothing animates twice.

Moving and resizing go straight back to the window manager through
`startSystemMove` and `startSystemResize`. That keeps snapping, edge
magnetism, the shadow, the resize cursors and the double click on the band.
The page only says which edge was grabbed.

### An animation a heavy window is allowed to skip

Animating geometry costs whatever the content's layout costs. Measured on
2026-09-20, on a WPF window over a hundred and twenty paragraphs of wrapping
text, one resize step costs 78 ms, because WPF lays the whole tree out inside
the size message. A 240 ms animation over that is three visible steps, which
look worse than none.

So every frame is timed. Two frames slower than `SlowMs` (40 ms, under thirty
a second) end the animation and put the window where it was going. A light
window gets the curve and a heavy one a clean snap, with nothing to configure.

The same measurement led to two changes in the WPF module:

- `Place` sets `Left`, `Top`, `Width` and `Height` in one `SetWindowPos`.
  Four property writes are four calls into Windows and four layout passes. On
  an empty window one call is 8.3 ms against 10.4. More important, it is
  atomic, so no frame shows the new size at the old position.
- The animation steps on `CompositionTarget.Rendering`, raised once per
  composed frame just before it goes out. A `DispatcherTimer` asked for 16 ms
  queues behind layout and input at the same priority. Over 361 ms of a live
  resize it gave 9 ticks where the compositor composed 14 frames.

### A gesture the application is told about

While a window is dragged by an edge, Windows runs a modal loop and every
pixel is a `WM_SIZE`. An application that reflows text on each one does its
most expensive work sixty times a second, for a layout nobody is reading yet.

The window procedure answers `WM_ENTERSIZEMOVE` and `WM_EXITSIZEMOVE` and
passes both ends of the gesture to the application. The library raises the
same signal around a state change it animates, because to an application a
maximise and an edge drag are the same thing:

```powershell
$chrome.OnSizing = { param($active) $view.FreezeText($active) }
```

The useful response is small. While the gesture lasts, give the panels that
wrap text an explicit width, so they are clipped instead of reflowed, and take
it off at the end for one last layout.

On the measured window a step went from 78 ms to 56.7 ms. On a real one, with
documents paginated under it, it lets a resize keep up with the edge.

## Why a Quick window and not a widget

`Window` is a `QQuickView` holding one QML `WebEngineView`, instead of a
widget `QWebEngineView` in a `QMainWindow`.

With widgets, every resize goes through Qt's widget backing store, which on
Qt 6 presents through the GPU three times, each with a vsync wait. That is 50
to 80 ms per step on any graphics backend, and a live resize stuttered at
under 20 frames a second. A Quick window has one swap chain and a resize costs
one frame, so the content follows the edge at the display's rate.

Vsync stays on. Without it, Windows 11 hands the flip model swap chain straight
to the screen and a pan tears into a horizontal wave.

## What the page owes the window

Two calls and some markup, all of it in
[starting an application](getting-started.md):

```javascript
Bridge.init();
initTitlebar();
```

`initTitlebar()` wires the band, the three window buttons and the eight `.rz`
strips, and subscribes to the window's two signals. The seven slots it calls
are already on `Bridge`:

| Slot | What it does |
|---|---|
| `winDrag` | Hands the drag to the window manager |
| `winDragFrom(x, y)` | The same, first putting the point the press landed on back under the cursor. The bar calls this one once the press has travelled |
| `winResize(edge)` | The same for one of n, s, e, w, ne, nw, se, sw |
| `winMinimize` | |
| `winMaximizeToggle` | |
| `winClose` | |
| `winIsMaximized` | What the page asks once, on start |

The two signals:

- `windowMaximized(bool)` comes on every maximise or restore, including one
  Windows did. `titlebar.js` swaps the button's glyph and puts `.maximized` on
  the body for a page to style.
- `windowMoving(bool)` is true while Windows runs its move or size loop (a
  drag of the band, a resize from an edge, a move from the keyboard).
  `titlebar.js` gives it to the page as `windowMoving()`, as
  `data-window-moving` on the root element and as a `windowmoving` event.

While it is true, a page holds whatever animates by itself: a pulse, a
breathing model, a canvas that redraws on a timer. What the user changes still
draws, and so does a resize.

Measured on an Intel adapter, a WebGL view redrawing ten times a second lost 1
to 20 % of the page's frames during a drag, against 0 to 2 % for a page where
only the DOM changed.

The names are the contract. A page written against them works with any
application built on this class, and a `QMainWindow` answers them too, so an
application can keep a widget window and still use this bridge.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/window-buttons.png">
<img src="img/gold-light/window-buttons.png" width="253" alt="The three window buttons: minimise, maximise and close, the close one red under the pointer">
</picture>

## The mark, when it is a way back

Most applications have a place they start from, and the way back to it is the
mark at the top left. The library draws the ring and takes the press, and the
application decides where it leads.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/titlebar-mark.png">
<img src="img/gold-light/titlebar-mark.png" width="276" alt="The mark on the band inside a round disc in the accent tint, with the mark itself turned accent: how it looks under the pointer">
</picture>

```javascript
function backToTheStart() { /* the application's own, whatever that means */ }

setBrandAction(backToTheStart, 'Back to the start');
setBrandAction(null);       // taken back: the mark is a mark again
```

Registering an action makes the button. A page that registers nothing keeps
the plain mark, with no ring. An application with nowhere to go back to for
now takes the action back. The hint is the application's own words, in its
language, on both `title` and `aria-label`.

The button is round and a little larger than the mark, and its negative
margins give back the room it takes. So the mark does not move, `.tbar-brand`
keeps the width the taper starts from, and the band keeps its shape with or
without the ring. A press on it is a press on a control, so it starts no
window move and a double press does not maximise.

It has three states, each a fill:

| State | Fill | Reads as |
|---|---|---|
| resting | `control-hover`, with `0 1px 3px shadow` | a thing, raised off the band |
| under the pointer, or `.on` | `accent-surface-hover`, mark in `accent-text` | the live thing |
| pressed | `accent-surface`, no shadow | down into the band |

- The disc shows before the pointer reaches it, so it can be found without
  hovering.
- `control-hover` is one step off the band in the palette's direction,
  lighter on a dark one and darker on a light one, so the disc reads as raised
  on all eight.
- The accent pair is the one the window uses for the tab you are on, the row
  you picked and the option that is set.
- Nothing is told apart by a contour, here or anywhere in a SlantUI window.
  The relief is the library's own shadow, which the press takes away.
- A mark drawn with `currentColor` turns accent whole. One drawn as an image
  keeps its own colours and gets the disc. The library does both, with no rule
  from the application.

## The title bar's shape

The band is clipped by `titlebar.js` instead of CSS, because the taper starts
where the application's name ends, and that is measured on the real layout.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/titlebar.png">
<img src="img/gold-light/titlebar.png" width="1240" alt="The oblique band: thick under the logo and the name, tapering down to a thin strip under the window buttons, with the credit line in the middle">
</picture>

Four metrics cut it, and a page can redefine any of them after `slantui.css`:

```
--tbar-h        the thick part, under the name
--tbar-thin     the thin part, under the buttons
--tbar-slant    how long the taper is
--tbar-join     the radius of the two rounded joints
```

Outside a browser the shape is drawn from the same four numbers. See
[outside a browser](beyond-the-browser.md).

## The strip under the band

Under the thin half of the band, 16 px of the title bar show. `titlebar.js`
paints them with whatever it measures directly under the bar, so the strip
never reads as a stripe between the band and the page.

## Before the page has drawn it

The band is the page's, and the page takes time. At a cold start Chromium
takes seconds to start, read the page and run its scripts before it paints.
Until then the top of the window was a dark rectangle with no title bar, which
could not be moved or closed and did not say whose it was.

So the window draws the band itself from its first frame, and gives it up once
the page has drawn its own. That is `slantui/shell/band.py`. It draws the same
band from the same sources, so nothing of it is written twice:

- The profile is `geometry.band_path`, the string the page clips with.
- Lengths are the metrics the stylesheets read (`--tbar-mark`,
  `--tbar-button`, `--fs-brand` and the rest, in `slantui/tokens/metrics.py`).
- Fills and inks are the roles the page's own rules give each part, read out
  of the stylesheet (`slantui.css.band_roles`).
- The strip under the thin half is the empty window's colour, as the page
  paints it while the loading screen is up.
- The name is set in the face the page's font stack gives on the machine, at
  the page's size, spacing and weight, and laid out as Chromium lays it out,
  because the oblique starts where the name ends.
- Qt rounds font sizes to whole pixels, which Chromium does not, and a
  variable face asked for 600 through Qt comes back Bold. So the name is shaped
  large and drawn at the exact size, with the weight on the axis.
- The boxes (the mark, the disc, the buttons) snap to device pixels as Chromium
  snaps them.
- The credit line, the three buttons and their hover come from the same text
  and the same four drawings.

On Windows, `slantui/shell/glyphs.py` draws the name and the credit line as
Chromium does:

- The coverage DirectWrite gives, in the mode Skia picks.
- Glyphs placed to a quarter of a pixel across.
- The face at the size Blink's font cache keeps, in hundredths of a pixel.
- Skia's correcting table and a 5-6-5 mask.
- An italic the face does not have, leaned by a quarter.
- Each stretch of text between two tags as a run of its own, starting on a
  layout unit.

Drawn by Qt, the same text came out a fifth lighter along its edges, and the
window's band looked soft until the page's arrived. Now every subpixel is
within a level or two of the page's, at 100 to 175 per cent.

The window's band works while it is up. A press moves the window through the
window manager, so snapping and Win+arrows keep working. A double click
maximises, the three buttons work and the eight resize strips are there. A
press on the mark's disc does nothing yet, because what the mark does is the
page's.

The name and the mark come from the page's markup (`.tbar-name`, and an image
element with the class `tbar-logo`), read with their structure and language.
A page that writes its name from a script leaves those elements empty. The
application then supplies the text through `words(attributes, lang)`, called
for each element inside the name with its attributes and the page's
`<html lang>`. It returns the text or None.

```python
def words(attrs, lang):
    return my_strings(lang).get(attrs.get("data-key"))

win = Window("ui/index.html", bridge=Backend(), title="My App",
             words=words, logo="ui/mark.svg", brand_action=True)
```

`logo` is the mark's picture, for a page that paints it from a stylesheet.
`brand_action` says the page makes the mark a button with `setBrandAction`, so
the window's band draws it in its disc.

### The handover

The page sets `data-band="shown"` on its root once its band is on screen. The
window polls for it every 50 ms, which needs only the page, because the
application's channel comes up later.

The moment that counts is the first frame the band is presented in, and the
browser reports it. `titlebar.js` marks the credit line for Element Timing and
writes it in the same call that cuts the band, so the first frame showing the
line has the band cut.

A `requestAnimationFrame` comes too early. Measured, the page ran two of them
120 ms before its first frame reached the screen, and a window that handed
over on them uncovered nothing.

After that frame the window lets two of its own frames through and fades its
band out over `--t-chg`. It fades because the window buttons' strokes and the
mark are still Qt's, antialiased a few shades apart from Chromium along their
edges. The profile, the fills, the strip, the thin half and the words match.

### Sharp in every frame

Measured frame by frame through a whole start, the band's words are as sharp
in every frame as in the last. Two things had to go for that:

- Windows' opening animation, a little smaller and growing, which left the
  words soft. The window switches the system's transition off for its
  appearance only and back on after its first frame, the same switch its
  state changes use.
- The reveal's blur, which moved on the compositor and made the engine draw
  all text in grey scale until it stopped. The blur now reads a registered
  property that the page moves itself (`layout.css`, under the loading
  screen). `tests/test_stylesheets.py` fails if a filter is transitioned or
  animated anywhere.

While the window's band is up, the loading screen holds back its handover, for
two seconds at most. Its reveal carries the strip across, and under the
window's band it would do so unseen.

`tests/test_band.py` holds the two bands together:

- Every part of the band in the stylesheets reads a metric.
- `band.py` writes no length and names no role.
- With the window switched on, it lays the two bands side by side and fails if
  the oblique, the profile, a colour, a word, a character's place or a glyph's
  pixels differ.
- Two more tests watch the start. The page's band keeps its ClearType through
  a whole reveal, and the window comes up already settled, with no frame of an
  opening animation.

## The loading screen

Every SlantUI application shows one, laid out the same on both halves of the
library: the brand in the middle of a ring, a figure, a line saying what is
happening, and a thin bar under it. The WPF version moves more, as
[outside a browser](beyond-the-browser.md) describes. In Qt it is one Python
object:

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

- It covers the application's window under the band. The band stays sharp, so
  the window can be moved and closed while it loads.
- Under the band it shows only the palette's surface, nothing of the page
  being put together.
- `hide()` hands over in one movement, `--t-reveal`: the ring grows a little
  and fades, the empty window thins out, and the page comes into focus.
- `veil=True` is for a wait in the middle of work, with the page in sight under
  a scrim.
- With no window, it opens a screen of its own until there is one. The two
  hand over without a seam because they are the same file.
- Use it over the application's window. A separate small window that
  disappears leaves the desktop empty for a moment.

How it moves:

- Over a window it follows the page's own loading, so an application that
  announces nothing still shows a load that moves. Announced steps only move
  the goal forward.
- The ring measures. The bar has no scale and only shows that the load is
  still going.
- `busy` drops the figure and turns the arc instead of filling it. The first
  announced step turns it back into a measure.
- Hiding closes the circle first, so a load never looks abandoned two thirds
  of the way round.
- The arc crosses what is left quickly, then drifts towards a third of what
  remains, so four seconds with nothing to report do not look like a stop.
- It beats on the event loop, so a call that blocks the loop holds the arc
  still. Announce steps around such a call.

## A minimum width the page decides

A step rail that keeps every label whole gives the window a minimum width.
Only the page knows it, because it depends on the text, the font the machine
actually has and the number of steps the application declares. So the page
measures the row once it is laid out and tells the window, which can refuse
the drag:

```python
@pyqtSlot(int, result=int)
def setMinWidth(self, width):
    return self.window.set_min_width(width)
```

The slot is yours to add. The seven chrome slots are the contract
`titlebar.js` calls, and nothing else belongs in that list. The number comes
back capped to the screen.

## The process, before the window

`Application` is a `QApplication` that does what Qt wants done in order,
before the first window:

- **The taskbar identity.** Without `app_id` the taskbar files the window
  under `pythonw.exe`. The button then takes Python's icon once the window is
  gone, and "Pin to taskbar" pins a bare interpreter that opens nothing. An
  installer writes the same id on the Start Menu shortcut.
- **The Chromium flags.** Chromium's defaults stay, GPU blocklist included, so
  a machine whose driver Chromium knows to be broken falls back to software
  compositing and still shows the application.
- **How the window presents.** Two settings on Windows, both `setdefault`, so
  an application that sets them first in its own environment is obeyed:
  - The swap chain uses the blit model (`QT_D3D_NO_FLIP`). With the flip
    model, a dragged window on a 4K display at 150 % moved every other
    refresh.
  - The scene graph draws with OpenGL when the first adapter is Intel's
    (`QSG_RHI_BACKEND`). QtWebEngine hands the page's frames to a Direct3D 11
    scene graph with no fence, and on an Intel UHD 630 the screen showed, for
    one refresh, a frame older than the one before. OpenGL locks the frame
    before reading it. Every other adapter keeps Direct3D 11.
- **The high DPI policy.** Pass through, so a 150 % display gets a 150 % UI
  and the page sees `devicePixelRatio` 1.5. A canvas sized from that ratio is
  never blurry on a scaled display.
- **`QtWebEngineQuick.initialize()`**, which Qt requires before the application
  object exists.

For a driver broken in a way Chromium does not know about, this draws every
SlantUI application in software:

```bash
set SLANTUI_SOFTWARE_RENDER=1
```

`Application(gpu=False)` does the same for one application.

## The same window in WPF

A PowerShell application that draws with WPF cannot have a Qt window. One call
to the module in `slantui/wpf` gives it the same window: the frame styles, the
same answer to `WM_NCCALCSIZE`, the same eight resize edges and the same
maximise that never zooms.

```powershell
$chrome = Install-SlantWindow -Window $window -Bold 'My' -Name ' App'
```

Both implementations answer the same Win32 messages for the same reasons, so
a fix to one belongs in the other. They differ only where the toolkit forces
it. WPF has no page inside the window, so the title bar is built as elements
and the application puts its own layout under it.

`OnSizing`, the self-measuring animation and `Place` are WPF's so far. Qt
hands moving and resizing to the window manager and draws through one swap
chain, so the cost they address does not arise there in the same way. The
signal would still be worth having if a page ever needs it.
[Outside a browser](beyond-the-browser.md) covers the WPF window in full.

## Off Windows

When `sys.platform` is not `win32`, `win32.py` does nothing, and the window
still opens, loads the page and talks to it. It loses the frame features,
which are answered in Windows messages: the system animations, the snap, the
shadow and the rounded corners. The tokens, the stylesheets, the scripts and
the exports are not Windows specific.

## Testing a window

Most of the suite is headless. The files that open a real window are switched
on by hand, because the window would steal focus in the middle of a run:

```bash
SLANTUI_SHOW_WINDOW=1 python -m pytest tests -q
```

They check the frame from the outside:

- The HWND carries the frame styles.
- No caption is ever laid out.
- A maximised window covers the work area and is never zoomed.
- The page's own chrome measures what the metrics say it should.

Run them after touching anything in `slantui/shell`, because the headless
suite cannot see the frame.

The same flag opens the WPF window in `tests/test_wpf.py`, which checks the
styles, the client area, the band's shape against the one Python draws, the
eight edges, the work area and the zoom state. Run it after touching
`slantui/wpf/SlantUI.psm1`.

## What to read next

- [Starting an application](getting-started.md), for the markup and the two
  calls this page assumes.
- [The roles](roles.md) and [palettes](palettes.md), for what is drawn inside
  the frame.
- [Outside a browser](beyond-the-browser.md), for the band in a toolkit with no
  stylesheets.
