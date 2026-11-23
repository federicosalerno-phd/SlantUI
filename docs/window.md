# The window

The look needs a frameless window, because the title bar is drawn by the page.
A frameless window on Windows loses the things nobody notices until they are
gone: the slide out of the taskbar, Aero Snap, the drop shadow, the rounded
corners. This page is what the library does to keep all of them, and what your
application has to do about it, which is mostly nothing.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/window.png">
<img src="img/gold-light/window.png" width="1240" alt="The window: the oblique band across the top, the step rail under it, the work area with the catalogue in it, and the side panel on the right">
</picture>

## Frameless, with a real frame

Qt's frameless window is a bare `WS_POPUP`, and Windows animates minimise,
restore, maximise and close only for windows that carry a real frame. Without
one, the window snapped in and out of the taskbar instead of sliding.

So the library does what Chromium and VS Code do:

1. Keep Qt's frameless hint, so Qt reports zero frame margins and lays the page
   out over the whole window.
2. Give the HWND the frame styles anyway: `WS_CAPTION | WS_THICKFRAME |
   WS_MINIMIZEBOX | WS_MAXIMIZEBOX | WS_SYSMENU`.
3. Answer `WM_NCCALCSIZE` with "the client area is the whole window", which
   takes the caption and the borders off again while the styles, and with them
   the animations, the DWM shadow and Aero Snap, stay.

`WM_NCACTIVATE` is answered as well, with `lParam` set to -1, which is the
documented way to say "do not repaint the caption". That is the one place a one
pixel caption line could still show, on a change of focus.

Two DWM attributes finish it. A framed window gets rounded corners for free and
a frameless one has to ask, or it is the only square window on the desktop. And
Windows 11 draws a light hairline around every window, which this design does
not want anywhere, so the DWM is told to draw none. Older Windows refuse both
attributes and nothing else depends on them.

All of it is in `slantui/shell/win32.py`, which takes a window handle as a
plain integer and does nothing at all off Windows.

## The window never zooms

This is the one departure from the code the look came out of, and it is the
part worth reading before changing anything.

Maximised is a state of the `Window` class, not of the HWND. Maximised means a
normal window animated onto the work area that reports itself maximised to the
page. Windows is never asked to zoom it.

The reason is the frame styles above. When Windows zooms a window that carries
them, it places it with the frame past the edge of the screen, eleven pixels on
every side at 150 %, and it keeps it there. For a window whose client area is
the whole window, that is eleven pixels of page cut off on all four sides.
Everything that might move it back was tried and measured: `WM_GETMINMAXINFO`
answered with the work area, `SetWindowPos` on the zoomed window, dropping
`WS_THICKFRAME` first. Windows proposes the right rectangle and then places the
framed one anyway.

Up to Qt 6.11.1 nobody met this, because Qt maximised a frameless window by
moving it onto the work area itself and never zoomed the HWND. Qt 6.11.2
(QTBUG-145092, picked back to 6.8) removed that special case and zooms a
frameless window like any other.

So the window maximises itself, and the three paths by which Windows would zoom
it anyway are covered:

- **Win+Up and the taskbar menu** arrive as `WM_SYSCOMMAND` and are routed to
  the window's own maximise, restore and minimise.
- **A drag to the top edge** zooms without asking, and that zoom is undone the
  moment Qt reports it.
- **A drag on the band of a maximised window** restores it under the cursor
  first, as Windows does, so the window follows the pointer instead of jumping.

## What it animates, and what Windows animates

Windows' own state transitions scale a snapshot of the last frame over a fixed
curve, which for a window like this one showed up as a jump. The window
animates its own geometry instead, over 240 ms, and the content is laid out and
drawn at every intermediate size. The DWM transition is switched off only
around the state change itself, so nothing animates twice.

Moving and resizing are the opposite: they are handed straight back to the
window manager, through `startSystemMove` and `startSystemResize`. That is what
keeps snapping, edge magnetism, the shadow, the resize cursors and the double
click on the band. The page never implements any of it; it says which edge was
grabbed and Windows does the rest.

### An animation a heavy window is allowed to skip

Animating a window's geometry costs whatever it costs to lay the content out,
and that is not the library's to decide. Measured on 2026-09-20, on a WPF
window with a hundred and twenty paragraphs of wrapping text under it: one step
of a resize costs **78 ms**, because WPF lays the whole tree out inside the size
message. Two hundred and forty milliseconds of hand animation over that is
three visible steps, and three steps read worse than no animation at all.

So the move measures itself. Each frame is timed, and two frames running slower
than `SlowMs` (40 ms, which is under thirty a second) end the animation and put
the window where it was going. A light window gets the curve; a heavy one gets
a clean snap instead of a stutter. Nothing has to be configured for this.

Two smaller things came out of the same measurement, and both are in the WPF
module:

- **one call, not four.** Writing `Left`, `Top`, `Width` and `Height` on a WPF
  window is four calls into Windows and four layout passes. `Place` is one
  `SetWindowPos` with all four numbers, which on an empty window costs 8.3 ms
  against 10.4, and, the part that matters more, is *atomic*: there is no frame
  in which the window is already the new size and still at the old position;
- **the frame clock, not a timer.** A `DispatcherTimer` asked for 16 ms queues
  behind layout and input at the same priority. Over 361 ms of a live resize it
  delivered 9 ticks where the compositor composed 14 frames. `CompositionTarget.Rendering`
  is raised once per composed frame, right before it goes out.

### A gesture the application is told about

Windows runs a modal loop while a window is dragged by an edge, and every pixel
of it is a `WM_SIZE`. An application that reflows text on each one is doing the
most expensive thing it owns, sixty times a second, for a layout nobody is
reading yet: the words go round under the hand.

The window procedure answers `WM_ENTERSIZEMOVE` and `WM_EXITSIZEMOVE` and hands
the two ends of the gesture to the application, and the library raises the same
signal around a state change it animates, because to an application a maximise
and a drag of an edge are the same thing:

```powershell
$chrome.OnSizing = { param($active) $view.FreezeText($active) }
```

What to do with it is the application's, and the useful thing is small: give
the panels that wrap text an explicit width while the gesture lasts, so they
are clipped instead of reflowed, and take it off at the end for one last
layout. On the measured window that took a step from 78 ms to 56.7 ms; on a
real one, with documents paginated under it, it is the difference between a
resize that follows the edge and one that lags behind it.

## Why a Quick window and not a widget

`Window` is a `QQuickView` holding one QML `WebEngineView`, and not a widget
`QWebEngineView` inside a `QMainWindow`. With widgets, every resize of the
window goes through Qt's widget backing store, which on Qt 6 presents through
the GPU three times per resize with a vsync wait each time, 50 to 80 ms per
step whatever the graphics backend. A live resize stuttered at under 20 frames
a second. A Quick window has one swap chain and a resize costs one frame, so
the content follows the window edge at the display's rate.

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
strips, and subscribes to the two signals the window sends back. The seven slots
it calls are already on `Bridge`:

| Slot | What it does |
|---|---|
| `winDrag` | Hands the drag to the window manager |
| `winDragFrom(x, y)` | The same, with the point the press landed on put back under the cursor first; the bar calls this one, once the press has travelled |
| `winResize(edge)` | The same for one of n, s, e, w, ne, nw, se, sw |
| `winMinimize` | |
| `winMaximizeToggle` | |
| `winClose` | |
| `winIsMaximized` | What the page asks once, on start |

The first signal is `windowMaximized(bool)`, and the window emits it whenever
it was maximised or restored, including when it was Windows that did it.
`titlebar.js` swaps the button's glyph on it and puts `.maximized` on the body,
so a page can style for it.

The second is `windowMoving(bool)`: true when Windows opens its move or size loop
on the window (a drag of the band, a resize from an edge, a move from the
keyboard), false when it closes it. `titlebar.js` puts it on the page as
`windowMoving()`, as `data-window-moving` on the root element and as a
`windowmoving` event, and a page holds what animates by itself until it is
false: a pulse, a breathing model, a canvas that redraws on a timer. Measured on
an Intel adapter, a WebGL view that kept redrawing ten times a second lost 1 to
20 % of the page's frames during a drag, against 0 to 2 % for a page where only
the DOM changed. What the user changes still draws, and so does a resize.

Their names are the contract. A page written against them works with any
application built on this class, and a `QMainWindow` answers all of it too,
which is what lets an application keep a widget window and still use this
bridge.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/window-buttons.png">
<img src="img/gold-light/window-buttons.png" width="253" alt="The three window buttons: minimise, maximise and close, the close one red under the pointer">
</picture>

## The mark, when it is a way back

Almost every application has a place it starts from, and the place to go back
to it is the same in all of them: the mark at the top left. The library draws
the ring and takes the press; where it leads is not its business.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/titlebar-mark.png">
<img src="img/gold-light/titlebar-mark.png" width="276" alt="The mark on the band inside a round disc in the accent tint, with the mark itself turned accent: how it looks under the pointer">
</picture>

```javascript
function backToTheStart() { /* the application's own, whatever that means */ }

setBrandAction(backToTheStart, 'Back to the start');
setBrandAction(null);       // taken back: the mark is a mark again
```

Registering an action is what makes the button. A page that registers nothing
keeps the plain mark it always had, because a ring that lights up under the
pointer and then does nothing is worse than no ring at all, and an application
that has nowhere to go back to right now says so by taking the action back.
The hint is the application's words, in the application's language, and it
lands on both `title` and `aria-label`.

The button is round, a little larger than the mark, and its negative margins
give back exactly the room its own size takes. So the mark does not move, and
`.tbar-brand` keeps the width the taper starts from. Nothing about the band's
shape changes when the ring comes and goes. A press on it is a press on a
control, so it starts no window move and a double press does not maximise.

Three states, three fills, and between them they say the whole thing:

| State | Fill | What it says |
|---|---|---|
| resting | `control-hover`, with `0 1px 3px shadow` | a thing, raised off the band |
| under the pointer, or `.on` | `accent-surface-hover`, mark in `accent-text` | the live thing |
| pressed | `accent-surface`, no shadow | down into the band |

The disc is there to see before anybody points at it, because a control that
cannot be found until it is hovered is a control most people never find.
`control-hover` is one step off the band in whichever direction the palette
goes, lighter on a dark one and darker on a light one, so the disc reads as
raised on all eight. The accent pair is the one the rest of the window uses
for the tab you are on, the row you picked and the option that is set. Nothing
is told apart by a contour, here or anywhere else in a SlantUI window: the
three states are fills, and the relief is the library's own shadow, which the
press takes away.

A mark drawn with `currentColor` turns accent whole; one drawn as an image
keeps its own colours and gets the disc. Both come out of the library, so an
application gets this without writing a rule.

## The title bar's shape

The band is clipped by `titlebar.js` and not by CSS, because its profile
depends on the real layout: the taper starts where the application's name ends,
so it is measured and not guessed.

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

The same four numbers are what the shape is drawn from outside a browser. See
[outside a browser](beyond-the-browser.md).

## The strip under the band

Under the thin half of the band, 16 px of the title bar show. That strip has
no colour of its own: `titlebar.js` paints it with whatever is directly under
the bar, measured, so it never reads as a stripe between the band and the page.

## Before the page has drawn it

The band is the page's, and the page takes time. A window opens, Chromium
starts, reads the page, runs its scripts and only then paints, and at a cold
start that is seconds. Until then the top of the window was the colour behind
the page with nothing on it: a dark rectangle with no title bar, which nobody
could move or close and which did not say whose it was.

So the window draws the band itself, from the first frame it shows, and gives
it up when the page has drawn its own. That is `slantui/shell/band.py`, and it
draws the same band, not a stand in for it:

- the profile is `geometry.band_path`, the string the page clips with;
- every length is a metric (`--tbar-mark`, `--tbar-button`, `--fs-brand` and
  the rest, in `slantui/tokens/metrics.py`), the same ones the stylesheets
  read, and every fill and ink is the role the page's own rule gives that part,
  read out of the stylesheet (`slantui.css.band_roles`). Nothing of the band is
  written twice. The strip under the thin half is the empty window's colour,
  as the page paints it while the loading screen is up;
- the name is set in the face the page's font stack gives on the machine, at
  the page's size, spacing and weight, and laid out the way Chromium lays it
  out, because where the name ends is where the oblique starts. Qt rounds a
  font's size to whole pixels and Chromium does not, and a variable face asked
  for 600 through Qt's weight comes back Bold, so the name is shaped large and
  drawn at the exact size with the weight on the axis. The boxes (the mark, the
  disc, the buttons) are snapped to device pixels the way Chromium snaps them;
- the glyphs are the page's pixels. On Windows the name and the credit line
  are drawn the way Chromium draws them (`slantui/shell/glyphs.py`): the
  coverage DirectWrite gives in the mode Skia picks, a glyph at a quarter of a
  pixel across, the face at the size Blink's font cache keeps (hundredths of a
  pixel), Skia's correcting table and a 5-6-5 mask, and an italic the face does
  not have leaned by a quarter. Drawn by Qt, the same text came out a fifth
  lighter along its edges, and the window's band read as the soft one until
  the page's arrived and brought it into focus. Now every subpixel of it is
  within a level or two of the page's, at 100 to 175 per cent. Every stretch of
  text between two tags is laid out as a run of its own, starting on a layout
  unit, as the page lays it out;
- the credit line, the three buttons and their hover are the page's, from the
  same text and the same four drawings.

It works while it is up: a press on it moves the window through the window
manager, so snapping and Win+arrows keep working, a double click maximises,
the three buttons do what they say, and the eight resize strips are there. A
press on the mark's disc does nothing yet, because what the mark does is the
page's.

What it says comes from the page's markup (`.tbar-name`, and an image
element with the class `tbar-logo`), read by the library, structure,
language and all. A page that writes its name from a script leaves the
elements empty, and the application says the one thing the library cannot
know, what they will hold: `words(attributes, lang)` is called for every
element inside the name with its attributes and the page's `<html lang>`, and
answers the text or None.

```python
def words(attrs, lang):
    return my_strings(lang).get(attrs.get("data-key"))

win = Window("ui/index.html", bridge=Backend(), title="My App",
             words=words, logo="ui/mark.svg", brand_action=True)
```

`logo` is the mark's picture for a page that paints it from a stylesheet, and
`brand_action` says the page makes the mark a button with `setBrandAction`,
which puts it in its disc.

**The handover.** The page says its band is on screen with `data-band="shown"`
on its root, and the window asks for it every 50 ms, which needs nothing but
the page: the channel is the application's and comes up later. The moment is
the frame the band is first *presented* in, and the browser reports it:
`titlebar.js` marks the credit line for Element Timing and writes it in the
same call that cuts the band, so the first frame the line is on screen in has
the band cut. A `requestAnimationFrame` is not that moment. Measured, the page
ran two of them 120 ms before its first frame reached the screen, and a window
that went on them uncovered nothing. The window then lets two of its own
frames through and takes its band away over `--t-chg`.

It is still a fade and not a cut, for what is left that is not the page's own
pixels: the window buttons' strokes and the mark, which Qt antialiases a few
shades apart from Chromium along their edges. The profile, the fills, the
strip, the thin half and the words come out the same.

**Sharp in every frame.** Measured frame by frame through a whole start, the
band's words are as sharp in every frame as in the last one, and two things
had to go for that. Windows brings a new window in with an animation of its
own, a little smaller and growing, and for those frames the words were soft:
the window switches the system's transition off for its appearance only and
back on once its first frame is out, the same switch its own state changes
use. And the loading screen's reveal moved the page's blur on the compositor,
which makes the engine draw every piece of text in grey scale until it stops:
the blur now reads a registered property that the page moves itself
(`layout.css`, under the loading screen), and `tests/test_stylesheets.py`
fails if a filter is transitioned or animated anywhere.

While the band is still the window's, the loading screen holds its handover
back: the strip is the page's to carry across on the reveal, and under the
window's band it would carry it unseen. It waits two seconds at the most.

`tests/test_band.py` holds the two bands together: every part of the band in
the stylesheets reads a metric, `band.py` writes no length and names no role,
and with the window switched on it lays the window's band and the page's side
by side and fails if the oblique, the profile, a colour, a word, a
character's place or a glyph's pixels part. Two more watch the start: the
page's band keeps its ClearType through a whole reveal, and the window comes
up already as it settles, with no frame of an opening animation.

## The loading screen

Every application on SlantUI shows one, laid out the same on both halves of
the library: the brand in the middle of a ring, a figure, a line saying what
is happening, and a thin bar under it. The WPF version moves more, and
[Outside a browser](beyond-the-browser.md) says how. This is the Qt one, and
on the Python side it is one object:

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

- It covers the application's own window under the band. The band stays
  sharp, so the window can be moved and closed while it loads.
- Under the band the window shows only the palette's surface, nothing of the
  page being put together behind it.
- `hide()` hands the window over in one movement, `--t-reveal`: the ring grows
  a little and fades, the empty window thins out, and the page comes into
  focus.
- `veil=True` is for a wait in the middle of work. The page stays in sight
  under a scrim.
- With no window, it opens a screen of its own for the seconds before there is
  a window at all. The two hand over without a seam because they are the same
  file.
- Use it over the application's window. A separate little window that
  disappears leaves the desktop empty for a moment.

How it moves:

- Over a window it follows the page's own loading by itself, so an
  application that announces nothing still shows a load that moves. Announced
  steps only ever move the goal forward.
- The ring measures. The bar has no scale and says one thing: the load is
  still going.
- `busy` drops the figure, because a figure with nothing behind it would be
  made up, and turns the arc instead of filling it. The first announced step
  turns it back into a measure.
- Hiding closes the circle before the screen goes, so a load never looks
  abandoned two thirds of the way round.
- The arc crosses what is left quickly, then drifts on towards a third of
  what remains, so four seconds with nothing to report do not look like a
  stop.
- It beats on the event loop, so a call that blocks the loop holds the arc
  still. Announce steps around such a call.

## A minimum width the page decides

A window whose step rail keeps every label whole has a width below which it
cannot go, and only the page knows it: it depends on the text, on the font the
machine actually has, and on how many steps the application declares. So the
page measures the row once it is laid out and tells the window, which is the
one that can refuse the drag:

```python
@pyqtSlot(int, result=int)
def setMinWidth(self, width):
    return self.window.set_min_width(width)
```

The slot is yours. The seven chrome slots are the contract `titlebar.js` calls
and nothing else belongs in that list. The number comes back capped to the
screen, because a minimum wider than the display is a window nobody can use.

## The process, before the window

`Application` is a `QApplication` that does four things Qt wants done in order
and before the first window:

- **The taskbar identity.** Without `app_id` the taskbar files the window under
  `pythonw.exe`: the button takes Python's icon once the window is gone, and
  "Pin to taskbar" pins a bare interpreter that opens nothing. An installer
  writes the same id on the Start Menu shortcut.
- **The Chromium flags.** Chromium's own defaults are kept, including its GPU
  blocklist, so a machine whose driver Chromium knows to be broken falls back
  to software compositing and still shows the application.
- **How the window presents.** On Windows the window's swap chain uses the
  blit model (`QT_D3D_NO_FLIP`): with the flip model a dragged window on a 4K
  display at 150 % moved every other refresh. And the scene graph draws with
  OpenGL when the first adapter is Intel's (`QSG_RHI_BACKEND`): QtWebEngine hands
  the page's frames to a Direct3D 11 scene graph with no fence, and on an Intel
  UHD 630 the screen showed, for one refresh, a frame older than the one before
  it, where OpenGL locks the frame before reading it. Every other adapter keeps
  Direct3D 11. Both are `setdefault`: an application that says otherwise in its
  own environment first is obeyed.
- **The high DPI policy.** Pass through, so a 150 % display gets a 150 % UI and
  the page sees `devicePixelRatio` 1.5. A page that sizes a canvas backing
  store from that ratio is never blurry on a scaled display.
- **`QtWebEngineQuick.initialize()`**, which Qt requires before the application
  object exists.

```bash
set SLANTUI_SOFTWARE_RENDER=1
```

draws every SlantUI application through software, for a machine with a driver
that is broken in a way Chromium does not know about. `Application(gpu=False)`
is the same switch for one application.

## The same window in WPF

Everything on this page is a Qt window, and a PowerShell application that
draws with WPF cannot have one. It can have the same window: the module in
`slantui/wpf` opens it with the frame styles behind it, the same answer to
`WM_NCCALCSIZE`, the same eight resize edges and the same maximise that never
zooms, from one call.

```powershell
$chrome = Install-SlantWindow -Window $window -Bold 'My' -Name ' App'
```

The two implementations answer the same Win32 messages for the same reasons,
so a fix to one is a fix worth making to the other. What differs is only what
the toolkit forces: WPF has no page inside the window, so the title bar is
built as elements and the application puts its own layout under it.

`OnSizing`, the self-measuring animation and `Place` are WPF's so far. Qt hands
moving and resizing back to the window manager and draws through one swap
chain, so the cost they answer does not arise there in the same way; the signal
itself would still be worth having if a page ever needs it.
[Outside a browser](beyond-the-browser.md) has the whole of it.

## Off Windows

`win32.py` does nothing at all when `sys.platform` is not `win32`, and the
window still opens, still loads the page and still talks to it. What it loses
is the frame: the system animations, the snap, the shadow and the rounded
corners are Windows features answered in Windows messages. The tokens, the
stylesheets, the scripts and the exports are not Windows specific at all.

## Testing a window

Most of the suite is headless. The files that open a real window are switched
on by hand, because a window that steals focus in the middle of a test run is
worse than a slow test:

```bash
SLANTUI_SHOW_WINDOW=1 python -m pytest tests -q
```

They check the frame from the outside: that the HWND carries the frame styles,
that no caption is ever laid out, that a maximised window covers the work area
and is never zoomed, and that the page's own chrome measures what the metrics
say it should.

Run them after touching anything in `slantui/shell`. The headless suite cannot
see the frame.

The same flag opens the WPF window in `tests/test_wpf.py`, which reads the
same facts from the outside: the styles, the client area, the band's shape
against the one the Python draws, the eight edges, the work area and the zoom
state. Run it after touching `slantui/wpf/SlantUI.psm1`.

## What to read next

- [Starting an application](getting-started.md), for the markup and the two
  calls this page assumes.
- [The roles](roles.md) and [palettes](palettes.md), for what is drawn inside
  the frame.
- [Outside a browser](beyond-the-browser.md), for the band in a toolkit with no
  stylesheets.
