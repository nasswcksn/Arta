---
name: "Arta — Minimalist Personal Finance"
description: "A bright, airy light-mode personal finance design system with crisp Plus Jakarta Sans typography, 20px card surfaces, and deepened Forest-to-Emerald Arta brand accents."
---

## Overview

Arta is a minimalist, bright, modern fintech personal finance companion in Indonesian Rupiah. A Deep Forest Green to Rich Emerald (`#063F2A` to `#0B6E4A`) diagonal/vertical gradient top header anchors each main screen, overlapped by a curved `#F5F8F7` off-white sheet (`28px` top radius). Pure white (`#FFFFFF`) elevated cards with `20px` corners and soft ambient shadows (`0 8px 24px rgba(8, 46, 32, 0.05)`) frame balances and transactions, while Deep Forest Slate (`#082E20`) grounds headings and iconography inside soft mint-tinted (`#E4F2EC`, `14px` radius) squares.

## Colors

The palette uses Arta's Deep Forest & Emerald Green system with zero blue hues, pairing high-contrast Deep Forest Slate ink with fresh emerald, soft mint, coral rose, and warm amber semantic accents.

```yaml
colors:
  emerald-primary: "#0B6E4A"
  hero-top: "#063F2A"
  hero-bottom: "#0B6E4A"
  deep-pine: "#082E20"
  mint-tint: "#E4F2EC"
  pearl: "#F2F6F4"
  emerald: "#148F64"
  coral-rose: "#F43F5E"
  warm-amber: "#F59E0B"
  income: "#148F64"
  income-text: "#0B6E4A"
  income-tint: "#E4F2EC"
  expense: "#F43F5E"
  expense-text: "#BC0B3B"
  expense-tint: "#FFF1F3"
  transfer: "#0B6E4A"
  transfer-text: "#082E20"
  transfer-tint: "#E4F2EC"
  reimburse: "#F59E0B"
  reimburse-text: "#855300"
  reimburse-tint: "#FFF7EB"
  reimburse-border: "#FDE6C4"
  wallet-cash: "#082E20"
  wallet-reserve: "#4A6B61"
  wallet-gopay: "#148F64"
  wallet-dana: "#0B6E4A"
  wallet-shopeepay: "#EE4D2D"
  wallet-ovo: "#063F2A"
  glass-surface: "#FFFFFF"
  light:
    primary: "#0B6E4A"
    on-primary: "#FFFFFF"
    surface: "#F5F8F7"
    surface-card: "#FFFFFF"
    surface-muted: "#E4F2EC"
    on-surface: "#082E20"
    on-surface-variant: "#4A6B61"
    outline: "#6B8B80"
    outline-variant: "#DCECE5"
```

## Typography

**Plus Jakarta Sans** drives all headlines, UI labels, and Indonesian Rupiah (`Rp`) figures. Every monetary value uses `tabular-nums` (`font-variant-numeric: tabular-nums`) so digits align cleanly across wallet cards, quick-log chips, and transaction rows.

```yaml
typography:
  display-lg:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 36px
    fontWeight: 700
    lineHeight: 42px
    letterSpacing: -0.75px
  display-lg-mobile:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 28px
    fontWeight: 700
    lineHeight: 34px
    letterSpacing: -0.5px
  headline-lg:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 24px
    fontWeight: 700
    lineHeight: 30px
    letterSpacing: -0.4px
  headline-lg-mobile:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 20px
    fontWeight: 700
    lineHeight: 26px
    letterSpacing: -0.3px
  headline-sm:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 16px
    fontWeight: 700
    lineHeight: 22px
    letterSpacing: -0.2px
  title-md:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 14px
    fontWeight: 600
    lineHeight: 20px
    letterSpacing: -0.1px
  body-md:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 14px
    fontWeight: 500
    lineHeight: 20px
    letterSpacing: 0px
  body-sm:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 12px
    fontWeight: 500
    lineHeight: 16px
    letterSpacing: 0px
  label-lg:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 13px
    fontWeight: 600
    lineHeight: 18px
    letterSpacing: 0px
  label-sm:
    fontFamily: "Plus Jakarta Sans"
    fontSize: 11px
    fontWeight: 600
    lineHeight: 14px
    letterSpacing: 0.1px
```

## Layout & Spacing

A mobile-first single-column layout (`max-w-[390px]` centered frame or full mobile viewport) built on a strict 4px/8px grid. Outer screen horizontal padding is `20px` (`page-x`), vertical section rhythm is `24px` (`section-gap`), and card internal padding is `16px` (`card-pad`). Bottom content reserves `104px` of clearance so the floating glassmorphism navigation bar never obscures the last transaction row.

```yaml
spacing:
  gutter-xs: 4px
  gutter-sm: 8px
  gutter-md: 12px
  card-pad: 16px
  page-x: 20px
  section-gap: 24px
  nav-clearance: 104px
```

## Elevation & Depth

Cards sit on `#FFFFFF` over the `#F5F8F7` off-white sheet with zero harsh borders and very soft ambient shadows (`0 8px 24px rgba(13, 59, 46, 0.05)`). The floating bottom navigation bar uses frosted translucent white glass (`rgba(255, 255, 255, 0.78)`), `20px` backdrop blur, a `1px` specular white border, and a soft drop shadow, flanking a centered `#0E7C5B` primary `+` button with a subtle green glow.

## Shapes

Generous rounded corners unify the layered architecture: `28px` (`sheet`) for the curved off-white content sheet overlapping the Emerald Green header, `20px` (`card`) for all elevated cards, `14px` (`icon-box`) for mint-tinted icon containers, `12px` (`DEFAULT`) for compact badges and inputs, and `9999px` (`full`) for chips, pills, and the floating glass navbar.

```yaml
rounded:
  sm: 8px
  DEFAULT: 12px
  icon-box: 14px
  md: 16px
  card: 20px
  lg: 24px
  sheet: 28px
  full: 9999px
```

## Motion & Micro-interaction

Interactions feel immediate and tactile. Quick-log chips and buttons respond within `100ms` with subtle opacity and scale feedback (`active:scale-95`), while balance visibility toggles and tab indicators transition smoothly over `150ms`. Nothing loops or animates purely for decoration.

```yaml
motion:
  tap-feedback:
    duration: 100ms
    delay: 0ms
    timingFunction: ease-out
  state-transition:
    duration: 150ms
    delay: 0ms
    timingFunction: cubic-bezier(0.2, 0, 0, 1)
```

## Voice & Content Strategy

- **Tone:** Friendly, concise, and practical—natural everyday Indonesian finance phrasing (`Total Saldo`, `Quick Log (3 Detik)`, `Transaksi Hari Ini`, `Reimburse Pending`).
- **Numbers & Currency:** Format Indonesian Rupiah with `Rp` prefix and period thousand separators (`Rp1.360.000`, `-Rp2.000`, `Rp50.000`). Use `tabular-nums` on every amount.
- **Capitalisation:** Title Case for section headers and wallet names; Sentence case for helper labels and metadata.

## Components

Component implementations live as individual HTML sticker sheet files in
`components/`. Each file contains the canonical, styled HTML components with
`<!-- COMPONENT: name -->` comment markers. Read each file before use.

- **Button** → `@components/button.html` — `button-primary`, `button-icon`, `button-with-icon`
- **Card** → `@components/card.html` — `card-elevated`, `card-action`, `card-interactive`, `card-interactive-2`
- **Chip** → `@components/chip.html` — `chip-action`, `chip-input`, `chip-with-icon`
- **Typography** → `@components/typography.html` — `typography-display`, `typography-body`, `typography-label`
