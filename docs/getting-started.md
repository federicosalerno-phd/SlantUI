# Starting an application

From an empty folder to one window on screen. The library draws the frame, the
title bar, the rail and the widget set. You write the page inside them and the
Python behind it.

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/tour/gold-dark-1.png">
<img src="img/tour/gold-light-1.png" width="1240" alt="The example window on its first step: the oblique band across the top, four steps in the rail, a start page on the stage with four large choices, two status cells and a drop card, and a side panel of controls">
</picture>

*`examples/tour` is the finished version of what this page builds. Open it
beside you while you read: `.venv\Scripts\python examples\tour\main.py`.*

## What it needs

- Python 3.10 or later.
- Windows for the window, because its frame is answered in Win32 (see
  [the window](window.md)).
- Nothing else for the tokens, the stylesheets and the exports, which run
  anywhere.

```bash
pip install "slantui[shell]"
```

The `shell` extra is PyQt6 with QtWebEngine, which only `slantui.shell`
imports. `slantui.tokens` has no dependencies, so a build step or a hook can
install the plain package and validate a palette on a bare machine.

## Four files

```
myapp/
  main.py          opens the window
  ui/index.html    the markup
  ui/app.css       your own rules, if you need any
  ui/app.js        your own script
```

`main.py` also writes `slantui.css` and `slantui.js` into `ui/` on every
start. They are not yours to edit and not worth committing.

### main.py

```python
import sys
from pathlib import Path

from slantui import css, js
from slantui.shell import Application, Bridge, Window, pyqtSignal, pyqtSlot

UI = Path(__file__).resolve().parent / "ui"


class Backend(Bridge):
    """Everything the page may ask of Python."""

    jobDone = pyqtSignal(str)

    @pyqtSlot(str, result=str)
    def greet(self, name):
        return "hello " + name


def main():
    (UI / "slantui.css").write_text(css.bundle(), encoding="utf-8")
    (UI / "slantui.js").write_text(js.bundle(), encoding="utf-8")

    app = Application("My App", app_id="Me.MyApp")
    win = Window(UI / "index.html", bridge=Backend(), title="My App",
                 size=(1280, 800), min_size=(1024, 640))
    win.show()
    return app.run()


if __name__ == "__main__":
    sys.exit(main())
```

**`Application` is a `QApplication` that does four things before it exists.**
Qt wants them in this order and before the first widget, so the constructor
does them for you:

1. The taskbar identity. `app_id` gives your window its own taskbar icon
   instead of Python's.
2. The Chromium flags.
3. The high DPI policy.
4. The WebEngine initialisation.

**The two `write_text` lines are how the page finds the library.** The window
loads the page from `file://`, so the page can only link files beside it.
SlantUI lives wherever pip put it.

- `css.bundle()` is the five stylesheets in load order, as one string.
- `js.bundle()` is the six scripts, the same way.

Writing them on every start puts a change in the library on screen the next
time the window opens.

**`Bridge` already carries the seven slots the title bar calls.** Your
subclass adds only what your application does.

### ui/index.html

```html
<!DOCTYPE html>
<html lang="en" data-palette="gold-dark">
<head>
<meta charset="UTF-8"/>
<title>My App</title>
<link rel="stylesheet" href="slantui.css"/>
<link rel="stylesheet" href="app.css"/>
</head>
<body>
<div class="app">

  <div class="titlebar">
    <div class="tbar-band"></div>
    <div class="tbar-brand">
      <span class="tbar-name"><b>My App</b></span>
    </div>
    <div class="tbar-drag"></div>
    <div class="tbar-btns">
      <div class="wbtn wbtn-min" title="Minimise">
        <svg viewBox="0 0 12 12"><line x1="2" y1="6" x2="10" y2="6"/></svg>
      </div>
      <div class="wbtn wbtn-max" title="Maximise">
        <svg viewBox="0 0 12 12"><rect x="2.5" y="2.5" width="7" height="7" rx="1"/></svg>
      </div>
      <div class="wbtn wbtn-close" title="Close">
        <svg viewBox="0 0 12 12"><line x1="3" y1="3" x2="9" y2="9"/><line x1="9" y1="3" x2="3" y2="9"/></svg>
      </div>
    </div>
  </div>

  <div class="work">
    <div class="main">
      <div class="stage">
        <button class="btn btn-1" id="hello">Say hello</button>
      </div>
    </div>
  </div>

</div>

<div class="rz rz-n"  data-edge="n"></div>
<div class="rz rz-s"  data-edge="s"></div>
<div class="rz rz-w"  data-edge="w"></div>
<div class="rz rz-e"  data-edge="e"></div>
<div class="rz rz-nw" data-edge="nw"></div>
<div class="rz rz-ne" data-edge="ne"></div>
<div class="rz rz-sw" data-edge="sw"></div>
<div class="rz rz-se" data-edge="se"></div>

<script src="qrc:///qtwebchannel/qwebchannel.js"></script>
<script src="slantui.js"></script>
<script src="app.js"></script>
</body>
</html>
```

The whole contract between a page and the window is four things:

1. **`data-palette` on `<html>`.** `palettes.css` keys on it. Without it the
   page draws in the default palette, `gold-dark`.
2. **A `.titlebar` block.** The window is frameless, so this is the title bar.
   - `.tbar-band` is the element the band's shape is clipped onto.
   - `.tbar-brand` holds the logo and the name. Its measured width is where
     the band's taper starts.
   - `.tbar-drag` is the rest of the bar.
   - `.tbar-btns` holds the three window buttons, found by their classes.
   - You do not write a `.tbar-credit`. `titlebar.js` creates and fills it,
     and that credit line is the licence's one condition.
3. **Eight `.rz` strips, anywhere in the body.** They are the resize edges.
   Each sends its `data-edge` to Windows, so the resize is the system's own,
   with its cursors and edge magnetism.
4. **`qwebchannel.js` before `slantui.js`.** Qt serves `qwebchannel.js` from
   its resources at that exact URL. Without it the bridge has no transport
   and the window buttons do nothing.

### ui/app.js

```javascript
Bridge.init();
initTitlebar();

document.getElementById('hello').onclick = function () {
  be('greet', 'world', function (answer) {
    console.log(answer);
  });
};
```

`Bridge.init()` connects the channel. `initTitlebar()` wires the band, the
buttons and the strips. Call them in that order.

After that, `be()` is the only way the page talks to Python:

```javascript
be('winDrag');                          // nothing to say, nothing back
be('runJob', 2400);                     // one argument
be('greet', 'world', function (s) {});  // an argument and an answer
beJson('appInfo', function (info) {});  // a slot that answers with JSON
Bridge.on('jobDone', function (text) {});   // a signal Python emits
```

- A trailing function is the callback, as usual in JavaScript. The rest goes
  to the slot.
- Calls made before the channel is up are queued.
- Subscriptions made before then connect when it comes up, so start up order
  does not matter.
- To hold the remote object yourself, ask for it with
  `Bridge.whenReady(function (obj) { ... })`.

### ui/app.css

Most applications need a handful of rules here, some none. The tour's sheet
has five. Every rule names roles, never colour values:

```css
/* yes */
.my-panel { background: var(--surface-3); color: var(--text-2); }

/* no */
.my-panel { background: #1A1A20; color: #E6E6EC; }
```

A hex value is correct on the palette you had open and wrong on the other
seven. [The roles](roles.md) lists the thirty one names you may use and what
each one is for.

## Run it

```bash
.venv\Scripts\python main.py
```

If the window does not look right:

- Plain Windows title bar above the page: the page is not loading
  `slantui.js`.
- Frameless, but the buttons do nothing: `qwebchannel.js` is missing, or
  `Bridge.init()` was never called.
- No colour at all: the stylesheets were not written next to the page.

## What to put in it

The window has four parts, and the markup above uses two. All four are in
this picture of `docs/gallery.html` running:

<picture>
<source media="(prefers-color-scheme: dark)" srcset="img/gold-dark/window.png">
<img src="img/gold-light/window.png" width="1240" alt="The gallery window: the oblique band across the top, the step rail under it, a toolbar strip over the work area, the catalogue of widgets in the middle and the side panel on the right">
</picture>

- **`.titlebar`**, the band. It holds the application's name, the licence
  line and the window buttons.
- **`.topbar`**, the step rail. `.tabbar` on the left, `.tb-gap` between,
  then `.tb-r` for what belongs to the window instead of to the step.
- **`.toolbar`**, the strip over the work area, for what acts on the thing
  under it.
- **`.rp`**, the side panel. A header, a body that scrolls and a footer that
  does not, so the buttons stay in one place on every step.

Those four and the `.stage` between them are the whole layout. They are
classes and not ids, so your page keeps its own ids and can hold two of
anything.

The widget set that goes inside them is in the
[README](../README.md#the-widget-set). Every widget is a cell in
`docs/gallery.html`, the catalogue every picture in these pages comes from.

## Shipping it

Your `requirements.txt` needs SlantUI in it:

```
slantui[shell]
```

Your installer also has to put `slantui.css` and `slantui.js` next to the
page, in one of two ways:

- At start, as `main.py` above does. This is the simple answer, and it works
  from a checkout and from an install.
- At install time, for an application that lands in a read only folder.

## Where to go next

- [The thirty one roles](roles.md), the vocabulary your stylesheet may use.
- [Palettes](palettes.md): the eight that ship, how to switch them, and how to
  build your own from five colours.
- [The window](window.md): what it does on Windows, and why.
- [Outside a browser](beyond-the-browser.md), for a toolkit that cannot read a
  stylesheet.
- [examples/README.md](../examples/README.md), the tour taken apart.
