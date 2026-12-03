# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

Three surfaces, one product: the native macOS app (AppKit and SwiftUI, macOS 15+ on Apple silicon), the usevolant.com website (vinext on Cloudflare Workers, including `/try`, `/extensions` and `/docs`), and Volant for iPhone and iPad (SwiftUI, iOS 26). Each follows its own platform's conventions; the Mac app follows macOS conventions, which Impeccable's iOS guidance only approximates.

## Users

Two primary audiences, weighted equally:

- **Developers who run coding agents** (Claude Code, Codex, OpenCode) on a Mac and want to see sessions waiting on them, answer supported questions, start ACP conversations, and check worktrees and local dev servers without leaving the keyboard.
- **Privacy-minded Mac power users** leaving Raycast, Alfred or Spotlight who want a launcher with no account, no telemetry and a sandbox they can verify.

Both reach the product through one global shortcut, many times a day, mid-task. On iPhone and iPad the job is narrower: notes, snippets, quicklinks and the calculator that follow them from the Mac.

## Product Purpose

Volant is a private, open-source launcher: find apps and files, get answers inline (math, units, currency, time zones), keep Markdown notes and encrypted clipboard history, control the Mac, run sandboxed extensions, and keep coding agents moving, all from one shortcut. Success is the owner never leaving their flow to do any of these, and never having to trust Volant with more than the task needs.

## Positioning

Three claims, held together without ranking:

1. **Architecture that enforces privacy.** The main app runs in the App Sandbox with no network entitlement. Network work goes through separate signed helpers with narrow APIs. Extensions are WebAssembly in their own sandboxed process; they plan URLs and Volant fetches only hosts the owner approved.
2. **Agent attention inside the launcher.** Herdr and Rex panes waiting on the owner, supported answers, ACP conversations, worktrees and dev servers.
3. **Open and accountless.** MIT licensed, no account, no telemetry; usage stats stay on the Mac.

Headline in use: "Your Mac. Your agents. One shortcut away."

## Operating Context

- The launcher is a non-activating panel summoned over whatever app is in front; typing, keyboard selection and Return are the main interaction, and Escape always backs out.
- Permissions (Bluetooth, Location, Accessibility) are asked on first use of the feature that needs them, never at launch.
- Settings, the Welcome window, Notes and AI Chat are ordinary windows; Rex Overview is a separate window.
- The website is where people evaluate, download (DMG, Homebrew cask) and read docs; `/try` runs Volant's real calculator and extensions compiled to WebAssembly in the browser; `/extensions` lists the signed catalog with a live, verified count.
- Releases ship through Sparkle; claims on the site must match the currently downloadable build (`docs/marketing-claims.md`).

## Capabilities and Constraints

- Feature inventory and behavior rules live in `AGENTS.md`, `README.md` and `docs/`; use the vocabulary in `docs/glossary.md` (helper/host, agent, session and extension each have a preferred meaning).
- Mac UI uses native materials and semantic colors and must render correctly in light and dark appearances.
- Color themes exist: System (the owner's macOS accent) and Volant (coral, `#c73c2a` light, `#ff7a5f` dark), plus others in `docs/color-themes.md`.
- User-facing strings come from String Catalogs; 14 shipped languages beyond English (`SHIPPED_LANGUAGES` in `tools/strings.py`), all unreviewed betas that copy must call betas.
- Website security headers and CSP are strict (`website/security-headers.json`): no inline-script or eval exceptions.
- No emoji in UI. US English. Raster images ship as `.webp`, vector as `.svg`.
- iOS shares notes through iCloud Drive and snippets/quicklinks through the settings-sync key-value store; it has widgets, a share extension and an optional dictation keyboard.

## Brand Commitments

- Name: Volant (formerly Vey; `docs/volant-rename.md`). Publisher: Mystic Coders.
- The website's canonical look is paper, ink and cobalt in light and dark (`website/app/home.css`, recorded in `DESIGN.md`); the coral wing is the logo mark. The docs' older dark graphite/coral styling is legacy, to be migrated (owner's decision, December 2, 2026).
- Voice: plain, precise, factual. Say what the product does and what it does not; state verification limits instead of blanket readiness claims. Never call the catalog a store, never say "Raycast extensions", never promise automatic updates of extensions.
- Branding assets: `docs/branding/`, `website/public/images/volant-icon.png`.

## Evidence on Hand

- Native captures with fictional data: `website/public/images/` (launcher light/dark, calculator, agent attention, chat context, Rex overview and panes, Live Notes, demo video poster) and `website/public/images/iphone/`.
- Interactive proof: `/try` runs real Volant code in the browser.
- Live catalog count from the signed index (`website/lib/catalog-feed.ts`); GitHub stars fetched at build.
- Security posture and reviews: `docs/security-posture.md`, `docs/security-review-2026-10-27.md`.
- Competitor reviews with dates: `docs/competitors.md`.
- Absent, never fabricate: testimonials, customer logos, user counts, benchmarks against competitors, press quotes. Website screenshots must come from the actual native views, never an HTML rebuild presented as the app; extension logos appear only on `/extensions`.

## Product Principles

1. **Ask only for what the task needs, when it needs it.** Permissions, network and data access are scoped to the moment of use.
2. **Claims match the shipped build.** Distinguish the downloadable release from merged work, and say what was verified and how.
3. **Stay in flow.** Keyboard first, one shortcut, nothing that pulls the owner out of the app they were in.
4. **Native over imitation.** Each surface uses its platform's controls, materials and conventions.
5. **Open by default.** Source, data formats (plain Markdown notes) and security reasoning are inspectable.

## Accessibility & Inclusion

- Light and dark appearances are both first class on every surface.
- Localized UI in 15 languages (English plus 14 betas); layouts must tolerate longer translated strings.
- No product-specific WCAG level has been set; treat it as undecided.
