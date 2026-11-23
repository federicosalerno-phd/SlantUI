# The scripts

Six classic scripts, no modules, because the embedded browser serves the page
from `file://`:

```
icons.js         the named signs a window is made of, as markup
theme.js         the roles read back off :root for a canvas, plus colour maths
bridge.js        the QWebChannel transport, with a queue for calls made too early
widgets.js       the dropdown, the jog, the number stepper, a section that opens,
                 text that has to fit on one line
titlebar.js      the oblique band, the window buttons, the resize strips, the credit,
                 the mark as a button
sounds.js        the few sounds a window makes, and the switch on the band (Ctrl+M)
```

```python
from slantui.js import SCRIPTS, path, bundle
```

The tests run all six in a bare V8 against a small fake DOM. Two of them need
more than a line: icons and sounds.

## Icons

A window says the same dozen things everywhere: close, open a file, undo,
something went wrong. A page asks for each one by name, so the same idea is
drawn the same way in every place:

```js
btn.innerHTML = icon('undo');
setIcon(btn, 'undo');
```

An entry is a path, the contents of an `<svg>`, or a character that has not
been drawn yet. `icon()` returns markup for all three:

```js
undo:  'M4 12a8 8 0 1 1 2.3 5.6'
close: { s: '<rect x="5" y="5" width="14" height="14" rx="2"/>' }
jog:   { g: '⇄' }
```

- A character from the font is a placeholder. Replacing it is one line in one
  place, and `iconReport()` says how many are left and which names still share
  a drawing.
- Everything is on a 24 by 24 grid and stroked, so one `stroke-width` per
  context sets the lot. `.wbtn svg` sets its own, because a twelve pixel button
  showing a twenty-four unit drawing halves every line.
- The one filled shape is the point. Every chevron, arrow and head is the same
  slim triangle, `arrowHead()` (half as wide as `ARROW_HEAD` of its length),
  and `arrowHeadPath()` gives an application the same head for its own arrows.

### A sign and its word

In a button, the sign and its word are aligned by their ink, not by their
boxes.

- `icon()` writes on the sign how much of its box the ink fills (`data-ink-w`,
  `data-ink-h`) and which sides end in a fill (`data-ink-fill`, the head of an
  arrow). The word goes in a `.btn-label`.
- `fitButtonWords()` sizes the sign so its ink is as tall as the word's
  capitals, measured at the display's scale in the button's colours, and keeps
  measuring as words, palette and scale change.
- The empty sides of both hang out of the group, which sits in the middle of
  the button to half a pixel.
- `iconInkAttrs()` writes the same measure on an application's own signs.

## Sounds

Some work is done by someone looking elsewhere, at a bench or at a device in
the hand. The window says a few things by ear as well: a step taken, a thing
saved, a picture taken, something that failed. A page asks for what a sound
means, and the library picks the sound:

```javascript
initSounds({ hints: { on: 'Sounds on', off: 'Sounds off' } });
playSound('confirm');
```

```html
<button class="btn" data-sound="forward">Next</button>
```

### The voices

- Seven of them: `forward` and `back`, `shutter`, `on` and `off`, `confirm`
  and `error`, between 32 and 196 ms long.
- Cut from Kenney's "Interface Sounds" and "UI Audio" (kenney.nl), public
  domain under CC0 1.0: two small glass bells, left to ring or damped at once,
  and two clicks, with no glide and no note under 1 kHz.
- Faded in and out so the first and last samples are zero, and all brought to
  one low loudness.
- Shipped inside `sounds.js` as samples, so nothing is loaded from anywhere.

### When they play

A sound that comes late is worse than none, so:

- `initSounds()` builds the audio buffers and opens the audio context, which
  stays open.
- A control with `data-sound` plays on the press itself (pointer down, Enter
  or Space), never on the release and never after an answer from the
  application. `soundLatency()` says what the engine adds after that.
- The same voice again too soon, or one that says less than the one before, is
  dropped. A quick run of steps makes a sound or two, never a burst.
- Nothing plays when the pointer passes over something, and nothing plays
  before `initSounds()`.
- The shell lets the page play sound from its first frame, without waiting for
  a press.

### The switch

- `initSounds()` puts a speaker first among the window buttons. It flips on
  the press, and Ctrl+M flips it from anywhere.
- Sounds are on until somebody turns them off. The choice is kept in the
  page's storage, or by the application when it passes `on` and `keep`. That
  is needed for the choice to outlive the window, because the engine's default
  profile forgets its storage when the window closes.
- `renderSound()` gives a voice as samples, through the same nodes, so what is
  measured is what is heard.

## What to read next

- [Starting an application](getting-started.md), for the page that loads them.
- [The window](window.md), for what `titlebar.js` and `bridge.js` talk to.
