---
name: Luminous Finance
colors:
  surface: '#13121b'
  surface-dim: '#13121b'
  surface-bright: '#393842'
  surface-container-lowest: '#0e0d16'
  surface-container-low: '#1b1b24'
  surface-container: '#1f1f28'
  surface-container-high: '#2a2933'
  surface-container-highest: '#35343e'
  on-surface: '#e4e1ee'
  on-surface-variant: '#c7c4d8'
  inverse-surface: '#e4e1ee'
  inverse-on-surface: '#302f39'
  outline: '#918fa1'
  outline-variant: '#464555'
  surface-tint: '#c3c0ff'
  primary: '#c3c0ff'
  on-primary: '#1d00a5'
  primary-container: '#4f46e5'
  on-primary-container: '#dad7ff'
  inverse-primary: '#4d44e3'
  secondary: '#6bd8cb'
  on-secondary: '#003732'
  secondary-container: '#29a195'
  on-secondary-container: '#00302b'
  tertiary: '#d0bcff'
  on-tertiary: '#3c0091'
  tertiary-container: '#6f3dd9'
  on-tertiary-container: '#e3d5ff'
  error: '#ffb4ab'
  on-error: '#690005'
  error-container: '#93000a'
  on-error-container: '#ffdad6'
  primary-fixed: '#e2dfff'
  primary-fixed-dim: '#c3c0ff'
  on-primary-fixed: '#0f0069'
  on-primary-fixed-variant: '#3323cc'
  secondary-fixed: '#89f5e7'
  secondary-fixed-dim: '#6bd8cb'
  on-secondary-fixed: '#00201d'
  on-secondary-fixed-variant: '#005049'
  tertiary-fixed: '#e9ddff'
  tertiary-fixed-dim: '#d0bcff'
  on-tertiary-fixed: '#23005c'
  on-tertiary-fixed-variant: '#5516be'
  background: '#13121b'
  on-background: '#e4e1ee'
  surface-variant: '#35343e'
typography:
  display-lg:
    fontFamily: Inter
    fontSize: 48px
    fontWeight: '700'
    lineHeight: 56px
    letterSpacing: -0.02em
  headline-lg:
    fontFamily: Inter
    fontSize: 32px
    fontWeight: '600'
    lineHeight: 40px
    letterSpacing: -0.01em
  headline-lg-mobile:
    fontFamily: Inter
    fontSize: 24px
    fontWeight: '600'
    lineHeight: 32px
  title-md:
    fontFamily: Inter
    fontSize: 20px
    fontWeight: '600'
    lineHeight: 28px
  body-lg:
    fontFamily: Inter
    fontSize: 16px
    fontWeight: '400'
    lineHeight: 24px
  body-sm:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '400'
    lineHeight: 20px
  label-caps:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '600'
    lineHeight: 16px
    letterSpacing: 0.05em
  data-mono:
    fontFamily: JetBrains Mono
    fontSize: 14px
    fontWeight: '500'
    lineHeight: 20px
rounded:
  sm: 0.25rem
  DEFAULT: 0.5rem
  md: 0.75rem
  lg: 1rem
  xl: 1.5rem
  full: 9999px
spacing:
  unit: 8px
  container-padding-mobile: 16px
  container-padding-desktop: 40px
  stack-gap: 24px
  grid-gutter: 20px
---

## Brand & Style

The design system is centered on a "Sophisticated Utility" narrative, specifically tailored for personal wealth management. It balances the serious nature of finance with a modern, approachable interface that reduces cognitive load and financial anxiety.

The aesthetic blends **Modern Minimalism** with **Glassmorphism** accents. The interface relies on deep, layered surfaces to create a sense of secure architecture. The primary emotional response should be one of calm control and clarity. High-contrast typography ensures data is the protagonist, while generous whitespace prevents the "spreadsheet fatigue" common in financial tools.

## Colors

This design system uses a **Dark-First** approach to create a premium, "night-mode" financial cockpit. 

- **Primary (Indigo):** Used for primary actions and brand presence. It conveys stability and institutional trust.
- **Secondary (Teal):** Used for growth indicators, savings goals, and secondary highlights.
- **Neutral Scale:** Built on a "Slate" palette. The background is a deep charcoal (#0F172A) to provide maximum depth. Surface colors use a lighter navy-gray (#1E293B) to define cards and containers.
- **Semantic Colors:** Green and Red are calibrated with high saturation to remain vibrant against dark backgrounds while maintaining WCAG 2.1 AA contrast ratios for legibility.

## Typography

The typography system utilizes **Inter** for its exceptional legibility and neutral, professional tone. To add a technical, precise feel to financial data, **JetBrains Mono** is introduced specifically for currency strings, transaction IDs, and mathematical values.

- **Headlines:** Use tight letter-spacing and semi-bold weights to create a strong visual anchor.
- **Data Display:** For large balance amounts, use `display-lg` with the data-mono font family.
- **Hierarchy:** Ensure `label-caps` is used for category headers (e.g., "RECENT TRANSACTIONS") in a medium-gray color to distinguish them from interactive content.

## Layout & Spacing

The design system employs a **Fluid-Fixed Hybrid Grid**. Mobile layouts use a 4-column system with 16px margins. Desktop layouts utilize a 12-column centered grid with a maximum width of 1280px.

- **Rhythm:** All spacing must be a multiple of 8px. 
- **Whitespace:** Use generous vertical stacking (24px or 32px) between major card sections to emphasize the minimal aesthetic.
- **Touch Targets:** Minimum interactive height is 44px for all mobile-relevant components.

## Elevation & Depth

Depth is established through **Tonal Layering** and **Subtle Shadows**. Since the theme is dark, traditional black shadows are replaced by "Glow" shadows (very low opacity primary color) or deep navy offsets.

- **Base Layer:** #0F172A (Background).
- **Surface Level 1:** #1E293B (Standard Cards). Features a 1px border of #334155 to define edges against the background.
- **Surface Level 2:** #334155 (Modals and Popovers). These use a 15% opacity primary color shadow to "lift" them off the base layers.
- **Glassmorphism:** Navigation bars and sticky headers should use a `backdrop-filter: blur(12px)` with a 70% opaque surface color.

## Shapes

The shape language is defined by **Soft Geometricism**. 
- **Standard Cards:** 16px (rounded-lg) is the default for all content containers.
- **Buttons:** 12px (between soft and pill) for primary actions, providing a distinct shape from the 16px cards.
- **Small Elements:** Tooltips and tags use 6px (rounded-sm) to maintain crispness at small scales.

## Components

### Buttons
- **Primary:** Solid Indigo (#4F46E5) with White text. High-contrast, no shadow.
- **Secondary:** Ghost style with a Primary border and Primary text.
- **Destructive:** Solid Red (#EF4444) only for final confirmations.

### Cards
Cards are the primary container. They must feature a subtle 1px border (#334155) and no heavy shadows unless they are interactive/hovered. Use 24px internal padding for standard cards.

### Input Fields
- **Default State:** Transparent background with a 1px Slate border (#4F46E5 at 20% opacity).
- **Active State:** 1px Primary Indigo border with a subtle Indigo glow (blur 4px).
- **Labels:** Floating or top-aligned using `label-caps` style.

### Lists & Transactions
Use a simple horizontal divider (1px #1E293B). Leading elements (icons/avatars) should be housed in a 40px rounded-lg container with a background color that matches the category (e.g., Green for income, Purple for shopping).

### Progress Bars / Gauges
For budget tracking, use thick 8px rounded tracks. The track background should be #334155, with the fill using Primary or Semantic colors.