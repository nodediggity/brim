# Movement

How Brim's views move, and why so little does.

## Overview

Motion is short and damped, never bouncy. What live events change never moves sideways, because with the probe on, events can arrive several times a second. Only what the user does slides, and only then does the popover's size animate. Hover answers at once, and the menu bar glyph never moves. Reduce Motion turns movement into cross-fades.

### The kinds of motion

Every animated change is one of five kinds of ``Motion``, whose timing comes from ``Motion/timing(reduceMotion:)``:

| Kind | For | Timing | With Reduce Motion |
|---|---|---|---|
| `data` | Bars, numbers and level colours following new token counts | A spring, 0.45 s | None |
| `live` | Cards and rows that live events add, remove or swap | Ease-out, 0.2 s, a fade only | The same |
| `layout` | Screens, banners and controls changing because the user did something | A spring, 0.3 s | Ease-in-out, 0.15 s |
| `expand` | The popover growing into the inspector or Compare, and back | A spring, 0.4 s | Ease-in-out, 0.15 s |
| `hover` | Hover feedback | Ease-out, 0.12 s | The same |

A spring is critically damped, with no bounce. Its duration is its perceptual duration, as SwiftUI and Core Animation measure a spring. ``Motion/Timing/progress(after:)`` gives the spring's curve, `1 − (1 + ωt)e^(−ωt)` with `ω = 2π / duration`. ``Motion/Timing/length`` gives the time the spring takes to come within a thousandth of its end. The eased curves are quadratic.

### The popover

``PopoverContentChange`` says how the popover's content changed from one view model to the next:

| Change | Means | Moves |
|---|---|---|
| Navigated | The user went deeper (to Ended or a session) or back. | The new screen fades in from 14 points to the trailing side when deeper, or to the leading side when back. A picture of the old screen fades out the other way. Both use `layout` timing, and the popover's height follows with the same timing. Views that an update rebuilds during the slide carry on through what's left of it. |
| Reformed | The live screen went between its empty states and the overview. | The old form goes at once, and the new one fades in with `live` timing, so two layouts never overlap. The height changes at once. |
| Updated | The same screen shows something new. | What changed in the screen moves, as the next section says. |

The popover's views are rebuilt on each change. The app therefore plays each animation explicitly, as Core Animation animations under named keys, from what was shown to what is. A layer takes its end state at once, so a snapshot shows the view at rest. A view in a hidden window, such as the panel before it opens, isn't animated, so the popover opens at rest. A picture of what was there is drawn only when it will be shown. Right to left, the trailing side is the left.

Growing into the inspector or Compare, and going back, fades the pane or the popover's own content in over a picture of what was there. That fade uses `expand` timing, as the panel grows or shrinks. Switching between the inspector and Compare fades the new pane in with `layout` timing.

The paused banner settles down from 6 points above as it's shown. When the banner goes, it's taken out of the layout at once, so the popover is measured without it. A picture of the banner then leaves, moving 6 points up. A row's hover cross-fades.

The panel's frame is moved a step on each frame that the display draws, along the timing's curve. AppKit's frame animation isn't used, because it keeps its window until it ends, and it can't be stopped or redirected. A size that a live change sets while the frame moves becomes the frame's end, so updates arriving mid-way don't cut the move short. Closing the panel stops the move. With no display drawing, as when the display sleeps, the panel lands on its end once the timing's length has passed. With Reduce Motion, the frame takes its size at once, and only what's in it cross-fades.

### Live updates

What's shown is made of elements, and each element is known by a key. The key is what the element stands for, such as a session's row, a request's row, a card by its kind, or a number by its role. An element that eases has a value too. Before an update rebuilds a screen, the app reads the keys and values shown. After the update, ``ShownElementsChange`` says which keys appeared and which went. It also says which kept their key but changed their value, as an ``EasedValue`` that rolls up as it grows and down as it falls. A value that becomes known, or stops being known, eases nothing.

| Element | Moves |
|---|---|
| Appeared | It fades in, with `live` timing unless it says otherwise. An element inside one that fades in fades with it, so a new app's card arrives whole. The relaunch button and its spinner, and a session's title and its rename field, fade with `layout` timing. A relaunch failure settles down from 6 points above, as the paused banner does. |
| Went | It goes at once, so two layouts never overlap. An element that settled down as it came leaves moving up instead, as a picture taken while it was drawn, unless what it was inside went too. |
| Kept, with a changed value | It eases from its old value with `data` timing. |

Two forms of one thing are different elements, so one form fades in in the other's place. These pairs work that way:

- `Responding` and the time since
- a request's spinner and its duration
- the focus's percentage and `Full`
- a bar and its stripes
- each kind of empty-state card
- a source in the header, in each of its states

Keys inside the focus are by role, not by session. When the next session takes the focus over, the layout stays, and the numbers and bars ease to the new values. Request rows are keyed by request, so the old rows go and the new ones fade in.

### Numbers and bars

AppKit has no numeric text transition, so a number rolls as a whole. When the number grew, a copy of the old number leaves upwards as the new one rises in from 8 points below. When it fell, they move the other way. Both use the `data` spring. Digits don't roll one by one, because the direction is what reads as growth. The presenters give each rolling number's value beside its words, because the words follow the locale.

Bars are drawn, so they ease by redrawing. A fill is drawn from its old value to its new one along the `data` timing, a step on each frame that the display draws. With no display drawing, the fill lands on its end. The focus's bar eases its whole fill, with its parts in proportion.

With Reduce Motion, `data` is instant, so numbers and bars change at once. Fades stay.

### The inspector

The inspector moves as the session it shows updates. It doesn't move when it shows another session or is shown again: those come in as they are.

- A chart bar that arrived, a projected slot included, rises from the baseline with `data` timing. With Reduce Motion, the bar fades in at its height with `live` timing instead. Projected slots redraw at once, because the projection changes as a whole.
- New conversation and timing rows fade in. The context used rolls, and so do the counts in the inspector's bar and window.
- Switching between Tokens and Timing cross-fades the content with `layout` timing.

### Idle animations

Only four animations run without a change. Each runs while its view's window is on screen and Reduce Motion is off, and it starts and stops as either changes. A closed popover's panel is only ordered out, so its views stay in their window. Going by whether the window is on screen also stops the animations while the display sleeps or the screen is locked.

- The Listening card's mark pings. A ring grows to 1.5 times its size while it fades out over 1.6 seconds. After a 1.2-second pause, the ping repeats.
- A responding session's status pill lights its dots in turn.
- A responding session's row pulses its dot.
- A reconnecting source's ring turns once a second.
