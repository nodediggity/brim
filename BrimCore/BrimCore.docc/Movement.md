# Movement

How Brim's views move, and why so little does.

## Overview

Motion is short and damped, never bouncy. What live events change never moves sideways, since with the probe on events can arrive several times a second; only what the user does slides, and only then does the popover's size animate. Hover answers at once, the menu bar glyph never moves, and Reduce Motion turns movement into cross-fades.

### The kinds of motion

Every animated change is one of five kinds of ``Motion``, whose timing comes from ``Motion/timing(reduceMotion:)``:

| Kind | For | Timing | With Reduce Motion |
|---|---|---|---|
| `data` | Bars, numbers and level colours following new token counts | A spring, 0.45 s | None |
| `live` | Cards and rows that live events add, remove or swap | Ease-out, 0.2 s, a fade only | The same |
| `layout` | Screens, banners and controls changing because the user did something | A spring, 0.3 s | Ease-in-out, 0.15 s |
| `expand` | The popover growing into the inspector or Compare, and back | A spring, 0.4 s | Ease-in-out, 0.15 s |
| `hover` | Hover feedback | Ease-out, 0.12 s | The same |

A spring is critically damped: its duration is its perceptual duration, as SwiftUI and Core Animation measure a spring, with no bounce. ``Motion/Timing/progress(after:)`` gives its curve, `1 − (1 + ωt)e^(−ωt)` with `ω = 2π / duration`, and ``Motion/Timing/length`` the time it takes to come within a thousandth of its end. The eased curves are quadratic.

### The popover

``PopoverContentChange`` says how the popover's content changed from one view model to the next:

- **Navigated**, deeper (to Ended or a session) or back. The new screen fades in from 14 points to the trailing side when deeper, the leading side when back, while a picture of the old screen fades out the other way, both with `layout` timing. The popover's height follows with the same timing. Views rebuilt by an update during the slide carry on through what's left of it.
- **Reformed**: the live screen went between its empty states and the overview. The old form goes at once and the new one fades in with `live` timing, so two layouts never overlap; the height changes at once.
- **Updated**: the same screen shows something new, and what changed in it moves, as the next section says.

The popover's views are rebuilt on each change, so the app plays each animation explicitly, as Core Animation animations under named keys, from what was shown to what is. A layer takes its end state at once, so a snapshot shows the view at rest. A view in a hidden window, such as the panel before it opens, isn't animated, so the popover opens at rest, and a picture of what was there is drawn only when it will be shown. Right to left, the trailing side is the left.

Growing into the inspector or Compare, and going back, fades the pane or the popover's own content in over a picture of what was there, with `expand` timing, as the panel grows or shrinks; switching between the inspector and Compare fades the new pane in with `layout` timing. The paused banner settles down from 6 points above as it's shown. When it goes it's taken out of the layout at once, so the popover is measured without it, and a picture of it leaves moving 6 points up. A row's hover cross-fades.

The panel's frame is moved a step each frame the display draws, along the timing's curve, rather than by AppKit's frame animation, which keeps its window until it ends and can't be stopped or redirected. A size a live change sets while it moves becomes its end, so updates arriving mid-way don't cut it short; closing stops it. With no display drawing, as when it sleeps, the panel lands on its end once the timing's length has passed. With Reduce Motion the frame takes its size at once, and only what's in it cross-fades.

### Live updates

What's shown is made of elements, each known by a key: what it stands for, such as a session's row, a request's row, a card by its kind or a number by its role. Where an element eases, it has a value too. Before an update rebuilds a screen, the app reads the keys and values shown; after it, ``ShownElementsChange`` says which keys appeared, which went and which kept their key but changed their value, as an ``EasedValue`` that rolls up as it grows and down as it falls. A value becoming or ceasing to be known eases nothing.

- **An element that appeared fades in**, with `live` timing unless it says otherwise. An element inside one that fades in fades with it, so a new app's card arrives whole. The relaunch button and its spinner, and a session's title and its rename field, fade with `layout` timing; a relaunch failure settles down from 6 points above, as the paused banner does.
- **An element that went goes at once**, so two layouts never overlap. One that settled down as it came leaves moving up instead, as a picture taken while it was drawn, unless what it was inside went too.
- **A kept element whose value changed eases** from its old value with `data` timing.

What's one form of a thing and what's another are different elements, so one fades in in the other's place: `Responding` and the time since, a request's spinner and its duration, the focus's percentage and `Full`, a bar and its stripes, each kind of empty-state card, and a source in the header in each of its states.

Keys inside the focus are by role, not by session, so when the next session takes it over, its layout stays and its numbers and bars ease to the new values; request rows are keyed by request, so the old ones go and the new ones fade in.

### Numbers and bars

AppKit has no numeric text transition, so a number rolls as a whole: a copy of the old one leaves upwards as the new one rises in from 8 points below when it grew, the other way when it fell, both on the `data` spring. Digits don't roll one by one; the direction is what reads as growth. The presenters give each rolling number's value beside its words, as the words follow the locale.

Bars are drawn, so they ease by redrawing: a fill is drawn from its old value to its new one along the `data` timing, a step each frame the display draws, landing on its end with no display drawing. The focus's bar eases its whole fill with its parts in proportion.

With Reduce Motion, `data` is instant, so numbers and bars change at once; fades stay.

### The inspector

The inspector moves as the session it shows updates, and not when it shows another session or is shown again, which come in as they are.

- A chart bar that arrived, a projected slot's included, rises from the baseline with `data` timing; with Reduce Motion it fades in at its height with `live` timing instead. Projected slots redraw at once, as the projection changes as a whole.
- New conversation and timing rows fade in, the context used rolls, and so do the counts in the inspector's bar and window.
- Switching Tokens and Timing cross-fades the content with `layout` timing.

### Idle animations

Only four animations run without a change, each while its view's window is on screen and Reduce Motion is off, starting and stopping as either changes. A closed popover's panel is only ordered out, so its views stay in their window; going by whether the window is on screen also stops them while the display sleeps or the screen is locked.

- The Listening card's mark pings: a ring grows to 1.5 times its size while fading out over 1.6 seconds, after a 1.2-second pause, again and again.
- A responding session's status pill lights its dots in turn.
- A responding session's row pulses its dot.
- A reconnecting source's ring turns, once a second.
