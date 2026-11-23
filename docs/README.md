# The gallery

`gallery.html` is a SlantUI window holding a catalogue of SlantUI, one cell
for every component the library draws, laid out for reading. Its shell (the
oblique band, the rail, the toolbar and the side panel) is the real one, so
shots of those are shots of the window you are looking at.

```bash
.venv\Scripts\python docs\capture.py            write docs/shots/
.venv\Scripts\python docs\capture.py --show     open it and leave it open
.venv\Scripts\python docs\capture.py --tour     the example's window as well
.venv\Scripts\python docs\splash.py             the WPF loading screen
.venv\Scripts\python docs\publish.py            copy what the pages show into docs/img/
```

What they need:

- `capture.py` needs SlantUI installed, as the example does:
  `pip install -e ".[shell,dev]"`.
- `splash.py` needs only Windows PowerShell.
- `publish.py` needs nothing.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/window.png">
<img src="img/gold-light/window.png" width="1240" alt="The gallery window: the catalogue in the work area, the eight palettes in the side panel">
</picture>

## How a picture gets made

There is no screenshot tool and no cropping by hand. The steps are:

1. The window renders the page.
2. `QQuickView.grabWindow()` returns the frame as a `QImage`.
3. The page says which rectangle of it to keep.

Every element with a `data-shot` attribute is one picture. `gallery.js`
answers six calls:

```
shotNames()        every name, in the order they appear
pose(name)         scroll it into view and put it in the state it is shot in
isolate(name)      empty every ancestor and hide everything else
shotRect(name)     what it covers, in CSS pixels of the viewport
unisolate()        put the page back
unpose()           take the state back off
```

Each shot is the real widget, drawn by the real window in the real palette,
so it cannot drift from what the library does.

Isolation leaves only the widget in the frame:

- Every ancestor of the shot has its fill removed.
- Everything that is not the shot is made invisible.
- `capture.py` clears the colour behind the page, so the frame comes back
  with real transparency around the widget.

The crop is what the shot paints (a fill, a border, a shadow or a glyph), not
the block it was laid out in, so a row of three buttons is cropped to the
buttons. A whole window is cut to the radius Windows rounds a window to.

Eight of the cells are states no markup can hold by itself: `dropdown-open`,
`picker-open`, `toast`, `spinner`, `progress`, `sheet`, `sheet-side` and
`titlebar-mark`.

- A popup only exists while it is open.
- The toast, the sheets and the scrim cards belong to the window, not to a
  cell.
- The mark's disc in the accent only shows under the pointer.

Each has an entry in `POSES` and a button in its cell, so someone browsing
the page can see it too.

## What comes out

```
docs/shots/<palette>/<name>.png     one per cell, for each palette
docs/shots/tour/<palette>-<n>.png   the example's window, with --tour
docs/shots/shots.json               what was written, and how big
```

- The manifest gives the CSS size of every shot, which is the width to give
  an `img` tag.
- The files are four times that size by default, so zooming in shows more.
- Glyphs use grey antialiasing, because subpixel fringes are tuned to one
  display's pixels and a picture is never viewed at the size it was drawn.

`--scale` fixes the device pixel ratio instead of taking the display's, so
the same command gives the same pixel sizes on a 100 % and a 150 % monitor.

At 4 the window is larger than any screen. The grab reads the scene graph,
which renders all of it, so nothing is lost. Chromium logs a line or two
about its GPU context, and the files are unaffected.

`--palettes` and `--shots` take comma separated lists. Use them to iterate
on one cell without waiting for a full run:

```bash
.venv\Scripts\python docs\capture.py --palettes gold-dark --shots buttons,chips
```

- A full run clears each palette's PNGs before writing them again, so a
  renamed shot leaves nothing behind, and writes the manifest.
- A run of one shot touches that file only and leaves the manifest alone.

## shots/ is not in the repository, img/ is

`docs/shots/` is generated and ignored by git. With `--tour` it is 334 files
and twenty four megabytes, and the pages show only a few. GitHub draws only
what is in the repository, so those few are copied into `docs/img/`, which is
tracked.

```bash
.venv\Scripts\python docs\publish.py           write docs/img/
.venv\Scripts\python docs\publish.py --check   say what is out of date
```

The pages are the only list of what is carried:

- Every picture a tracked markdown file points at under `docs/img` is copied
  from the same path under `docs/shots`.
- A file no page points at any more is deleted on the next run.

`tests/test_readme.py` checks the other side. It fails when:

- a page shows a picture the repository has not got
- the folder carries one no page shows
- a page points into `docs/shots`
- a published picture is not what the last capture wrote
- an `img` tag gives a width other than the one the shot was taken at

The two checks that need `docs/shots` skip where it is missing, which is
every clone but the one the pictures are made on.

## The loading screen is shot somewhere else

`splash.py` writes `docs/shots/<palette>/splash.png` and has nothing to do
with the gallery.

The screen it shoots is the WPF half of the library, drawn on its own thread
through a `HostVisual`. A `RenderTargetBitmap` of a window leaves the
`HostVisual` out, so an ordinary picture of that window has a hole where the
screen should be.

So the tool takes two pictures and lays them together:

1. The window renders itself, band and blurred page and all.
2. `Snapshot` returns what the drawing thread has on screen.
3. The two are matched in scale and cut to the corner radius
   Windows cuts a window to, as `capture.py` cuts its own.

The page under the veil is the gallery's own `window.png` without its band,
put back into a real window. Under fourteen pixels of blur it cannot be read.
It is there so the light and the shapes behind the scrim come from a real
page instead of a flat fill.

- `splash.py` needs `capture.py` to have run first, because it shoots over
  what that wrote.
- It writes into the same folders, so `publish.py` carries `splash.png` into
  `docs/img` like any other picture a page shows.
- `splash.png` is not in the manifest, which `capture.py` writes and which
  counts a full run of `capture.py` only.

Everything else in this folder is source.
