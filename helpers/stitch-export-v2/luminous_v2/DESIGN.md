---
name: Luminous V2
colors:
  surface: '#13121b'
  surface-dim: '#13121b'
  surface-bright: '#393842'
  surface-container-lowest: '#0e0d16'
  surface-container-low: '#1c1a24'
  surface-container: '#1f1f28'
  surface-container-high: '#2a2933'
  surface-container-highest: '#35343e'
  on-surface: '#e5e0ee'
  on-surface-variant: '#c8c5d0'
  inverse-surface: '#e5e0ee'
  inverse-on-surface: '#312f39'
  outline: '#928f9a'
  outline-variant: '#47464f'
  surface-tint: '#c3c0ff'
  primary: '#e2dfff'
  on-primary: '#2c2a5e'
  primary-container: '#c3c0ff'
  on-primary-container: '#4e4c83'
  inverse-primary: '#5a5890'
  secondary: '#6bd8cb'
  on-secondary: '#003732'
  secondary-container: '#29a195'
  on-secondary-container: '#00302b'
  tertiary: '#e9ddff'
  on-tertiary: '#37265e'
  tertiary-container: '#d0bcff'
  on-tertiary-container: '#594983'
  error: '#ffb4ab'
  on-error: '#690005'
  error-container: '#93000a'
  on-error-container: '#ffdad6'
  primary-fixed: '#e3dfff'
  primary-fixed-dim: '#c3c0ff'
  on-primary-fixed: '#161349'
  on-primary-fixed-variant: '#434176'
  secondary-fixed: '#89f5e7'
  secondary-fixed-dim: '#6bd8cb'
  on-secondary-fixed: '#00201d'
  on-secondary-fixed-variant: '#005049'
  tertiary-fixed: '#e9ddff'
  tertiary-fixed-dim: '#d0bcff'
  on-tertiary-fixed: '#210f48'
  on-tertiary-fixed-variant: '#4d3d76'
  background: '#13121b'
  on-background: '#e5e0ee'
  surface-variant: '#35343e'
  ledger-green: '#29a195'
  glass-stroke: rgba(255, 255, 255, 0.12)
typography:
  display-hero:
    fontFamily: Inter
    fontSize: 56px
    fontWeight: '700'
    lineHeight: 64px
    letterSpacing: -0.03em
  display-hero-mobile:
    fontFamily: Inter
    fontSize: 40px
    fontWeight: '700'
    lineHeight: 48px
    letterSpacing: -0.02em
  headline-lg:
    fontFamily: Inter
    fontSize: 32px
    fontWeight: '600'
    lineHeight: 40px
    letterSpacing: -0.01em
  body-lg:
    fontFamily: Inter
    fontSize: 16px
    fontWeight: '400'
    lineHeight: 24px
  label-caps:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '600'
    lineHeight: 16px
    letterSpacing: 0.06em
  data-mono:
    fontFamily: jetbrainsMono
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
  card-padding: 24px
  hero-gap: 48px
  gutter-mobile: 16px
  gutter-desktop: 32px
---

## Brand & Style

The design system evolves into a premium, high-fidelity visual language defined by a dual-layer material logic. It targets a sophisticated audience that demands clarity and luxury in financial management. 

The aesthetic is a hybrid of **Modern Minimalism** and **Glassmorphism**. The system distinguishes between "Content Surfaces"—which prioritize high-contrast readability—and "Floating Chrome"—which utilizes light refraction and translucency to create a sense of depth and architectural hierarchy. The tone is confident, technical, and serene, evoking the feeling of a high-end digital cockpit.

## Colors

The palette remains anchored in a deep, dark-first architecture. 

- **Primary & Accents:** The core brand colors (Indigo, Teal, and Lavender) are used primarily for interactive states and financial status indicators. The **Personal Ledger Green** (#29a195) is reserved for growth and positive balance accents.
- **Material Logic:** 
    - **Solid Surface:** `#13121b` is used for the base environment and primary content cards to ensure zero-compromise legibility.
    - **Glass Material:** Floating elements use a translucent treatment of the surface color with a `backdrop-blur-xl`.
- **Light Refraction:** A subtle, near-white highlight is applied to the top edge of floating glass components to simulate a physical light source.

## Typography

Typography focuses on "Hero Numbers"—treating balances and totals as the primary visual anchor. 

- **Display Scale:** Use `display-hero` for primary financial totals. These should be accompanied by generous vertical padding to allow the numbers to "breathe."
- **Functional Data:** Use **JetBrains Mono** for all transaction amounts, percentages, and tallies to maintain a technical, high-precision feel.
- **Lean Copy:** Secondary copy and captions are minimized. Rely on the typographic hierarchy and icon placement to convey meaning rather than long strings of text. All caps are used sparingly for category headers to maintain a clean, organized structure.

## Layout & Spacing

The layout uses a **Fluid Grid** approach with high-impact margins. 

- **Internal Padding:** Cards and containers use a generous 24px internal padding to reinforce the premium feel.
- **Grid Models:** 
    - **Mobile:** 4-column grid with 16px margins.
    - **Tablet/Desktop:** 12-column grid with a maximum content width of 1200px.
- **Rhythm:** A strict 8px baseline grid is enforced. Section-level spacing (e.g., between a hero balance and a transaction list) should use larger increments like 48px (`hero-gap`) to clearly separate information clusters.

## Elevation & Depth

Depth is categorized into two functional tiers:

1.  **Base Layer (Solid):** Content surfaces (the main screen, lists, and information cards) are flat and opaque. They sit at the lowest elevation to ensure text is sharp and backgrounds are predictable.
2.  **Floating Tier (Glass):** Nav bars, Bottom Sheets, FABs, and Modals hover above the base. These use a `backdrop-blur-xl` and a subtle 1px top-edge border (`glass-stroke`) to simulate a "refractive" highlight. As users scroll, these elements increase in transparency slightly to showcase the content passing beneath them.
3.  **Shadows:** Only used for the Floating Tier. Shadows are ultra-diffused, using a large blur radius with very low opacity to avoid a heavy "dirty" look on the dark surface.

## Shapes

The shape language is rounded and organic, moving away from rigid blocks to a more approachable "floating card" aesthetic.

- **Cards:** All containers use `rounded-lg` (16px) or `rounded-xl` (24px) for a soft, floating appearance. Full-width blocks are avoided in favor of inset cards with visible margins.
- **Controls:** All interactive controls (segmented pickers, toggles, sliders) are strictly **pill-shaped** (rounded-full).
- **Icons:** All category and interactive icons are housed in a circular badge container, creating a consistent "token" language throughout the app.

## Components

### Buttons & Indicators
- **Primary Buttons:** High-confidence pill shapes with bold typography.
- **Segmented Controls:** Use a fluid sliding highlight—a physical-feeling "pill" that glides between options with a spring-based transition.

### Floating Chrome
- **Nav Bars & Bottom Sheets:** Must utilize the glass material logic. The top edge features a subtle light-refraction stroke. Content behind these bars is visible but heavily blurred.

### Cards
- **Floating Cards:** Replaces all full-width list items. These sit inset from the screen edges with a consistent margin. Internal padding is increased to 24px to ensure a spacious, luxury feel.

### Categories
- **Circular Badges:** Every category (e.g., Shopping, Transport) uses a circular icon container. The background color of the circle should be a 20% opacity version of the category color to remain vibrant yet integrated.

### Motion
- **Physics:** Transitions use "weighty" springs. Elements should not just fade; they should settle into place with a subtle bounce.
- **Refraction:** When scrolling, the glass elements should have a slight parallax or shift in their highlight stroke to simulate light moving across a physical surface.