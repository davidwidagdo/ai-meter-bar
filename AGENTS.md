# AGENTS.md

## Design system

- The design reference lives in the private design-system repo (`~/Documents/Personal/design-system`), folder
  `native/ai-meter-bar/` (tokens, components, patterns); its README holds the shared rules.
- Every design change here (a colour, a size, a component, a pattern, a menu item) updates that folder in the same
  piece of work and adds a row to the design-system `CHANGELOG.md`: what changed, why, and which projects use it.
- A new token or pattern goes into the design system first, then into the code.
- No hard-coded colours, spacing, radius or font sizes: use `enum UI` in `macos-app/Sources/PopoverKit.swift`; a
  missing value becomes a `UI` constant (and a design-system token) first.
