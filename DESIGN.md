---
name: Volant
description: A private, open-source launcher for macOS. Your Mac. Your agents. One shortcut away.
colors:
  paper: "#f7f7f2"
  night: "#141b22"
  ink: "#202c35"
  frost: "#edf0f4"
  card-white: "#ffffff"
  card-night: "#1c2630"
  slate: "#56636d"
  slate-mist: "#adb9c5"
  rule: "#d8ddd9"
  rule-night: "#35424e"
  cobalt: "#244dba"
  cobalt-deep: "#193b91"
  periwinkle: "#a8c0ff"
  periwinkle-pale: "#c4d4ff"
  on-cobalt: "#ffffff"
  on-periwinkle: "#142448"
  sage-wash: "#e9ede8"
  sage-night: "#1c2833"
  product-surface: "#e6eceb"
  product-surface-night: "#1f2b36"
  product-border: "#d4dddb"
  product-border-night: "#3b4b5a"
  selection: "#cfdbf6"
  selection-night: "#304b7c"
  coral-mark: "#ff8b78"
  error: "#b42318"
  error-night: "#ff8a7a"
typography:
  display:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif"
    fontSize: "clamp(54px, 5.4vw, 78px)"
    fontWeight: 600
    lineHeight: 1.02
    letterSpacing: "-4px"
  headline:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif"
    fontSize: "36px"
    fontWeight: 550
    lineHeight: 1.15
    letterSpacing: "-1.3px"
  title:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif"
    fontSize: "19px"
    fontWeight: 650
    lineHeight: 1.3
    letterSpacing: "-0.5px"
  lede:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif"
    fontSize: "18px"
    fontWeight: 400
    lineHeight: 1.65
  body:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif"
    fontSize: "15px"
    fontWeight: 400
    lineHeight: 1.7
  label:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif"
    fontSize: "11px"
    fontWeight: 700
    lineHeight: 1.6
    letterSpacing: "1.6px"
  mono:
    fontFamily: "ui-monospace, monospace"
    fontSize: "12px"
    fontWeight: 400
rounded:
  control: "6px"
  inset: "7px"
  row: "9px"
  surface: "12px"
  window: "14px"
  pill: "999px"
spacing:
  xs: "7px"
  sm: "13px"
  md: "20px"
  lg: "36px"
  xl: "56px"
  container: "1160px"
components:
  button-primary:
    backgroundColor: "{colors.cobalt}"
    textColor: "{colors.on-cobalt}"
    typography: "{typography.title}"
    rounded: "{rounded.control}"
    padding: "15px 20px"
  button-primary-hover:
    backgroundColor: "{colors.cobalt-deep}"
    textColor: "{colors.on-cobalt}"
  button-primary-dark:
    backgroundColor: "{colors.periwinkle}"
    textColor: "{colors.on-periwinkle}"
  button-primary-dark-hover:
    backgroundColor: "{colors.periwinkle-pale}"
  button-small:
    backgroundColor: "{colors.cobalt}"
    textColor: "{colors.on-cobalt}"
    rounded: "{rounded.control}"
    padding: "10px 16px"
  nav-star:
    backgroundColor: "transparent"
    textColor: "{colors.ink}"
    rounded: "8px"
    height: "32px"
    padding: "0 11px"
  announce-pill:
    backgroundColor: "{colors.card-white}"
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
    padding: "6px 12px"
  surface-card:
    backgroundColor: "{colors.card-white}"
    rounded: "{rounded.surface}"
    padding: "36px 40px"
  launcher-window:
    backgroundColor: "{colors.card-white}"
    textColor: "{colors.ink}"
    rounded: "{rounded.window}"
  launcher-row-selected:
    backgroundColor: "{colors.selection}"
    textColor: "{colors.ink}"
    rounded: "{rounded.row}"
  product-frame:
    backgroundColor: "{colors.product-surface}"
    rounded: "{rounded.surface}"
    padding: "26px 18px 17px"
---

# Design System: Volant

## Overview

**Creative North Star: "The Native Window"**

The website behaves like a well-made Mac app opened in a browser. System type (SF on a Mac) carries every word, surfaces are quiet paper or night slate with hairline rules, and the hero is the launcher itself: a real native capture or the in-browser launcher running Volant's own code. Keyboard hints (`kbd`, typed queries, the caret) and product captures do the persuading; decoration stays out of the way, as it would in a good native window.

Density sits between a product page and a preferences pane: generous section rhythm, compact controls, short measured lines of muted body text beneath confident, tightly tracked headings. Light and dark are equal appearances, chosen by the visitor's system or the header's appearance button, never a dark-only marketing skin. One cool voice, cobalt in light and periwinkle in dark, marks every action and link. The coral wing mark is the single warm note and belongs to the logo alone.

Controls are tactile and confident: solid filled primary buttons that lift on hover, firm 600 to 650 weights on anything clickable, and clear pressed and focused states. The restraint is in the surfaces around them, not in the controls themselves.

**Key Characteristics:**
- System font stack, tight negative tracking on display and headline sizes.
- Paper (`#f7f7f2`) and night slate (`#141b22`) grounds; white or slate cards with 1px rules.
- One accent per appearance: cobalt in light, periwinkle in dark.
- Real native captures or real in-browser Volant code as the hero; never an HTML imitation.
- Gently rounded shapes (6px controls up to 14px windows), pills only for announcements and chips.
- Light and dark both first class, with a three-state System/Light/Dark appearance button.

## Colors

A cool, ink-on-paper palette with a single blue voice that shifts from cobalt to periwinkle between appearances, and one coral note reserved for the mark.

### Primary
- **Cobalt** (light) / **Periwinkle** (dark): the only interactive color. Primary buttons, inline links, the hero's emphasized word (`em`), kickers, feature icons, focus outlines and the status dot. Hover deepens cobalt to **Cobalt Deep** in light and lifts periwinkle to **Periwinkle Pale** in dark. Text on the filled button is white in light and **On Periwinkle** navy in dark.

### Secondary
- **Coral Mark**: the wing in `brand-mark.svg` and the favicon. It is brand identity, not UI color.

### Neutral
- **Paper** (light) / **Night** (dark): page background.
- **Ink** (light) / **Frost** (dark): headings and primary text.
- **Slate** (light) / **Slate Mist** (dark): body copy, captions, nav links, fine print. Most paragraph text is this color, not ink.
- **Card White** / **Card Night**: raised surfaces such as the launcher window, the WebAssembly card, the announcement pill and the appearance button's hover.
- **Rule** / **Rule Night**: every 1px border and divider.
- **Sage Wash** / **Sage Night**: the quiet tinted panel behind the agents section, chips and filters.
- **Product Surface** and **Product Border** (each with a night pair): the tray a native capture sits in, slightly cooler than the page so the capture reads as an object.
- **Selection** / **Selection Night**: text selection and the launcher's selected row.
- **Error** / **Error Night**: launcher error text only.

### Named Rules
**The One Voice Rule.** Each appearance has exactly one accent. Never add a second UI color for emphasis; use weight, size or the sage wash instead.

**The Mark Stays Coral Rule.** Coral appears in the wing mark and nowhere else on canonical pages. A coral button, link or highlight is a regression to the legacy docs look.

**The Paired Token Rule.** Every color is declared as a `light-dark()` pair on `.home-refresh`. A new color without its night partner is incomplete.

## Typography

**Display Font:** System UI (`-apple-system`, BlinkMacSystemFont, Segoe UI, sans-serif)
**Body Font:** the same system stack
**Label/Mono Font:** `ui-monospace` for typed queries, code, and the Homebrew command

**Character:** One family, the one the visitor's own OS uses, so the page reads as native. Hierarchy comes from size, weight and tracking alone: heavy and tight at the top, light and airy in the body.

### Hierarchy
- **Display** (600, clamp(54px, 5.4vw, 78px), 1.02, -4px tracking): the hero headline only. 58px with -3px tracking under 1000px; 62px on phones.
- **Headline** (550, 36px, 1.15, -1.3px): section headings. 30px on phones; the agents panel uses 34px and the download band 30px.
- **Title** (650, 19px, 1.3, -0.5px): feature and card headings.
- **Lede** (400, 18px, 1.65): the hero intro, max 440px wide (620px on the try-led hero). 16px under 1000px.
- **Body** (400, 15px, 1.7): section copy in Slate, max about 335px to 680px depending on column.
- **Label** (700, 11px, 1.6px tracking, set in capitals): kickers above headings, in the accent color. The product-capture label drops to 9px.
- **Small** (12 to 13px, 600 to 650 for links): requirements line, proof strip, secondary links, captions (10px).

### Named Rules
**The Tight Top Rule.** Tracking tightens as size grows: -4px at display, -1.3px at headline, -0.5px at title, none in body. Never track body text negatively.

**The Bold Controls Rule.** Anything clickable (buttons, text links, the announce pill) is set at 600 to 650. Body text never goes above 400.

## Layout

A centered column, `min(1160px, 100% - 96px)`, narrowing to `100% - 56px` under 1000px and `100% - 40px` under 760px. The header is 88px tall with a bottom rule; on phones it wraps and the nav drops to a full-width row.

Sections stack on a 56px vertical rhythm (35px on phones), separated by 1px rules rather than background bands. Two-column compositions use slightly unequal tracks (1fr / 1.08fr for the hero, 0.8fr / 1.2fr for privacy and FAQ) with 36px to 100px gaps; feature grids run four columns, then two under 1000px, then one under 760px, where each item becomes a 28px icon column beside its text. The proof strip is a single ruled line of short claims that turns into a two-column grid on phones.

Never let a long token widen the page: grids use `minmax(0, 1fr)` and code wraps with `overflow-wrap: anywhere`.

## Elevation & Depth

Mostly flat: depth comes from tonal layering (paper, then card or product tray, then capture) and 1px rules. Shadow is reserved for the one object that is a window, the launcher.

### Shadow Vocabulary
- **Window** (`box-shadow: 0 18px 50px light-dark(rgba(32, 44, 53, 0.12), rgba(0, 0, 0, 0.45))`): the in-browser launcher card only.

### Named Rules
**The One Window Rule.** Only something that is a window in the app (the launcher) casts a shadow. Cards, panels and captures stay flat and use a border.

**The Tilted Tray Rule.** The hero's native capture sits in a product tray rotated -1deg on desktop and straightened on phones. It is the only rotated element on the site.

## Shapes

Gently rounded throughout, scaling with the size of the object: 6px for buttons, 7px for images inside a tray, 8px for the GitHub star control, 9px for launcher rows, 12px for cards, panels and trays, 14px for the launcher window. Pills (999px) are reserved for the announcement link, the appearance button and launcher chips. Borders are always 1px solid in the Rule color; status dots are 6px circles in the accent.

## Components

### Buttons
Tactile and confident: solid, weighty, and they move when touched.
- **Shape:** gently rounded (6px).
- **Primary:** filled cobalt with white text in light, periwinkle with navy text in dark; 600 weight, 15px by 20px padding, an arrow icon trailing at a 20px gap.
- **Hover / Focus:** hover deepens (light) or lightens (dark) the fill and lifts the button 2px over 0.2s; no underline. Focus shows a 2px accent outline. Reduced motion removes the transition.
- **Small:** same fill at 10px by 16px and 12px type, used in the header.
- **Secondary:** a text link at 13px, 600 weight, accent color, with a trailing arrow; underlines at 4px offset on hover.

### Chips
- **Announce pill:** card background, 1px rule, pill radius, 14px/600 ink text with a trailing arrow; the border turns accent on hover and focus.
- **Launcher chips and filters:** sage-wash fill, pill or 8px radius, muted text.

### Cards / Containers
- **Corner Style:** 12px.
- **Background:** card white/night for content cards; sage wash for the agents panel; product surface for capture trays.
- **Shadow Strategy:** none; see The One Window Rule.
- **Border:** 1px Rule.
- **Internal Padding:** 36px by 40px (26px by 22px on phones).

### Navigation
- **Header:** brand on the left (30px coral wing plus the "volant." wordmark, its dot in the accent), text links in Slate at 13px with 22px gaps, then the appearance button, the GitHub star control and the small Download button.
- **Hover:** links underline at 4px offset; the star control's border turns accent.
- **Appearance button:** a 34px circular icon button cycling System, Light and Dark, labeled with the current and next choice.
- **Mobile:** the nav wraps to its own full-width row; the star control hides.

### Launcher Window (signature)
The in-browser launcher on the home page and `/try`, running Volant's real code. A card-white window with a 14px radius, 1px rule and the Window shadow. A 22px search field across the top over a rule, result rows with 9px radius whose selected row fills with Selection, a 5px-rounded icon, title in ink and subtitle and kind in Slate, and a ruled footer of keyboard hints. Errors use the Error pair.

### Product Tray (signature)
A native capture presented as an object: product-surface fill, product-border rule, 12px radius, a 9px capitals label with an accent dot above the image, the capture itself at 7px radius, and a centered 10px caption underneath.

## Do's and Don'ts

### Do:
- **Do** build new pages inside `SiteShell` so they get `.home-refresh` tokens, the appearance button and both appearances.
- **Do** use the paired tokens (`var(--primary)`, `var(--muted-foreground)`, `var(--border)`) rather than literal hex values.
- **Do** show the product with native captures in a product tray, or with the in-browser launcher running real Volant code, labeled as such.
- **Do** keep primary controls filled, 600 weight or heavier, with a visible hover lift and a 2px accent focus outline.
- **Do** check every page in light and dark and at phone width with no horizontal scroll.

### Don't:
- **Don't** use coral for buttons, links or highlights on canonical pages; coral is the mark only.
- **Don't** extend the legacy graphite/coral docs styling (`.docs-*`, dark-only `:root` in `globals.css`); migrate docs to the canonical tokens instead.
- **Don't** add shadows to cards or panels; only the launcher window casts one.
- **Don't** present an HTML rebuild of the launcher as a screenshot of the app.
- **Don't** add a web font; the system stack is the brand.
- **Don't** use emoji in UI.
