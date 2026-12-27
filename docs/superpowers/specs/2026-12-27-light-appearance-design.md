# Light, Dark and Automatic appearance

**Why:** the app is dark only. People should be able to read it in bright places and have it match their device.
Approved by Coach Steve on 2026-12-27, to ship as 3.18.0.

## What people get
- An **Appearance** setting: Automatic (the default), Light, Dark. In Settings on every device, and in the View menu on the Mac.
- It applies at once, covers pop-up windows, and is remembered on that device.
- Light: a soft blue-gray page with slightly lighter cards, near-black text, deeper accent colours, a softer glow. Same logo, fonts and pink buttons. Nothing large is white: the first version was, and it was hard on the eyes.
- Dark looks exactly as it did in 3.17.0.

## Rules
- Text on photos and videos stays white on dark shading in both looks.
- Text and accent colours reach 4.5:1 contrast on the light page and card.
- Snow and icicles turn pale blue in light. The Home night-court scene stays a night scene.
- No new dependencies. macOS 13 and iOS 18 still supported.

## Approaches
1. **Adaptive colours in Theme (picked).** Each named colour holds a light and a dark value, so most pages change without edits.
2. Two theme objects passed through the environment: every view would need rewriting for the same result.
3. Colours in the asset catalogue: works, but splits the palette from the code that explains it.

The choice sets the appearance of the whole app (Mac) or window (iPhone, iPad), not `preferredColorScheme`,
which doesn't reliably go back to Automatic or reach open sheets.

## Steps
1. `App/Appearance.swift`: the setting and applying it. Adaptive colours in `App/Theme.swift`.
2. Replace hard-coded white, black and dark-panel colours in every view; remove the forced dark scheme.
3. Holiday layer.
4. Check every page and pop-up in both looks on Mac, iPhone and iPad, switching while a sheet is open, and Automatic following the system.
