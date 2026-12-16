# Accessibility

What VoiceOver, the keyboard and Increase Contrast meet in Brim, and the AppKit behaviour behind it.

## Overview

Every surface reads as one element per thing the user meets: a row, a card, a bar or a number is one sentence, its exactness included, and its pieces are not read again. Decorations are hidden, colour is never the only signal, and what a tooltip explains is also VoiceOver's help.

### What VoiceOver reads

- **Controls are read through their cells.** AppKit gives VoiceOver an image or a label by its cell, so hiding a decoration hides the cell too.
- **A combined element has no children.** A view read as one sentence (`readAsOne`) is given none, so VoiceOver can't step into it and read its pieces again.
- **Drawn elements are kept.** The charts' bars and the tables' rows are drawn, not views, so each is an `NSAccessibilityElement`. A view keeps them until it shows something else: one made on each query is gone before VoiceOver reads it.
- **Tooltips are help.** AppKit gives an element's tooltip to VoiceOver as its help; a tooltip on a view that isn't an element, such as a simulator's UDID on its header's row, is set as the element's help instead. So are the tooltips of a combined element's pieces, such as a fill's exactness or a run picker's detail, which VoiceOver would otherwise never reach.

### The popover's focus

The popover redraws its screen when what it shows changes. Rows take the keyboard's focus under Full Keyboard Access, as buttons do, and under VoiceOver, which moves the focus with its cursor onto what can take it. A redrawn screen gives the focus back to the row with the focused one's identifier, so the user keeps their place. An app can't read VoiceOver's cursor itself, so on text that can't take focus it may lose its place as the screen is redrawn. A navigation tells VoiceOver the layout changed, naming the new screen's first element. A row or a run picker takes Space, Return and Enter as a button does: once per press, and not with a modifier.

### Announcements

A failure that appears in place is announced: a relaunch that failed, from a list or the session screen, a source that failed and a predicate the log tool rejected. Each view model says what's new since the last one shown, ``PopoverContentViewModel/announcements(since:)``, ``PopoverHeaderViewModel/announcements(since:)`` and ``SettingsViewModel/Predicate/announcements(since:)``, and nothing on a first showing. The popover announces only on an update of the same screen, as a failure seen again on coming back is read with the screen. Announcements are posted to the window, or to the app outside one, since VoiceOver doesn't speak one posted to a view. Those made together are joined into one, as each would cut off the one before. Thresholds crossed are told by notifications instead.

### Contrast

Under Increase Contrast the amber, red and blue accents take deeper tones, 7:1 against the window's background in light and dark. AppKit gives apps the plain appearance for a high-contrast name, so a colour reads the setting as it's drawn rather than matching the system's high-contrast appearances.
