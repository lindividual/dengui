# Design Tokens & Multi-Platform Theming (`dengui/tokens`)

Dengui keeps visual styling **outside** `dengui/core` and the 6-symbol ABI. Colors, typography, Liquid Glass, and Material 3 live in native shells (`SwiftUI`, `Jetpack Compose`, `Web DOM`), while `dengui/tokens` keeps brand assets, structural grid metrics, and WCAG contrast invariants synchronized at build time.

## Why Build-Time Tokens (Instead of `ViewModel` Styling)

- **Preserve native ergonomics**: iOS keeps `UIColor.label`, Increased Contrast, and Dynamic Type; Android keeps `MaterialTheme.colorScheme` and Compose `Dp`/`sp`; Web keeps `light-dark()` CSS variables.
- **Keep wire diffs small**: `ViewModel` JSON carries semantic domain state (`ThemeMode`, status enums), never hex strings or pixel constants.
- **Catch contrast regressions before a simulator runs**: `dengui tokens` audits declared foreground/background pairs across light and dark modes (with sRGB alpha compositing) on every run.

## Two Token Kinds

1. **Concrete cross-platform values** (identical across Web, iOS, and Android):
   - Brand & fixed colors: `{ "light": "#30714A", "dark": "#78E5A4" }` or `{ "fixed": "#17171A" }` (supports `#RRGGBB` and `#RRGGBBAA`).
   - Structural grid metrics (`pt`, `px`, `rem`): spacing ladders, corner radii, row heights, avatar sizes.
2. **Platform-resolved semantic aliases** (shared name, native implementation per target):
   - Colors: `ios: "system:<UIColorProperty>"` (e.g. `"system:label"`, `"system:systemGroupedBackground"`) and `android: "m3:<ColorSchemeProperty>"` (e.g. `"m3:onSurface"`, `"m3:background"`).
   - Typography: `ios: "<Font.TextStyle>"` (e.g. `"headline"`, `"caption"`) and `android: "<TypographyStyle>"` (e.g. `"titleMedium"`, `"bodySmall"`).

## Minimal `tokens.json`

```json
{
  "name": "Madolumo",
  "css_prefix": "md",
  "colors": [
    {
      "group": "accent",
      "tokens": [
        { "name": "primary", "light": "#30714A", "dark": "#78E5A4" },
        { "name": "on_primary", "light": "#FFFFFF", "dark": "#17171A" }
      ]
    },
    {
      "group": "ink",
      "tokens": [
        {
          "name": "primary",
          "light": "#000000",
          "dark": "#FFFFFF",
          "ios": "system:label",
          "android": "m3:onSurface"
        }
      ]
    }
  ],
  "dimensions": [
    {
      "group": "space",
      "unit": "pt",
      "tokens": [
        { "name": "tight", "value": 8 },
        { "name": "block", "value": 16 }
      ]
    }
  ],
  "contrast_checks": [
    {
      "fg": "accent.on_primary",
      "bg": "accent.primary",
      "mode": "both",
      "min_ratio": 4.5
    }
  ]
}
```

## CLI Usage & Gates

```sh
# Emit CSS, SwiftUI, Jetpack Compose, TypeScript, and MoonBit role enums
moon run --target native scripts/cmd/dengui -- tokens demos/madolumo_register/tokens.json \
  --css web/tokens.generated.css \
  --swift hosts/ios/madolumo_register/Generated/MadolumoTokensGenerated.swift \
  --kotlin hosts/android/madolumo-register/src/main/java/ai/dengui/madolumo/register/generated/MadolumoTokensGenerated.kt \
  --kotlin-package ai.dengui.madolumo.register.generated \
  --ts web/tokens.generated.ts \
  --mbt app/theme_roles.mbt

# Fail CI if any generated file has drifted from tokens.json
moon run --target native scripts/cmd/dengui -- tokens demos/madolumo_register/tokens.json \
  --swift hosts/ios/madolumo_register/Generated/MadolumoTokensGenerated.swift \
  --kotlin hosts/android/madolumo-register/src/main/java/ai/dengui/madolumo/register/generated/MadolumoTokensGenerated.kt \
  --kotlin-package ai.dengui.madolumo.register.generated --check

# Run WCAG 2.1 contrast audit without writing files
moon run --target native scripts/cmd/dengui -- tokens demos/madolumo_register/tokens.json --audit-only
```

When a pair fails its threshold (for example, keeping white text on dark-mode `#78E5A4`), `dengui tokens` exits non-zero before generating outputs:

```text
contrast error: [dark] contrast check failed: 'accent.on_primary' (#FFFFFF) on 'accent.primary' (#78E5A4) has ratio 1.61:1, requires >= 4.50:1
```

## Runtime Theme Switching

To support user-selectable light/dark/system themes without changing the ABI:

1. Store `theme_mode` (`system | light | dark`) in your MoonBit `Model` and persist it via `storage.set`.
2. Project `theme_mode` on a small `theme` slice (or use the generated `<Name>ThemeMode` enum from `--mbt`).
3. Apply it natively in each shell:
   - **SwiftUI**: `.preferredColorScheme(...)`
   - **Jetpack Compose**: `<Name>Theme(darkTheme = ...)`
   - **Web**: `document.documentElement.style.colorScheme = ...`

## Reference Implementation

- Token spec: [demos/madolumo_register/tokens.json](../demos/madolumo_register/tokens.json)
- iOS alias & consumption: [Tokens.swift](../hosts/ios/madolumo_register/Design/Tokens.swift) and [Metrics.swift](../hosts/ios/madolumo_register/Design/Metrics.swift)
- Android `MadolumoTheme` & palette consumption: [MadolumoDesign.kt](../hosts/android/madolumo-register/src/main/java/ai/dengui/madolumo/register/MadolumoDesign.kt) and [MainActivity.kt](../hosts/android/madolumo-register/src/main/java/ai/dengui/madolumo/register/MainActivity.kt)
