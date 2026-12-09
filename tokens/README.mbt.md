# `dengui/tokens`

Pure-MoonBit design-token parser, WCAG 2.1 contrast auditor, and multi-platform emitter (`CSS`, `SwiftUI`, `Jetpack Compose`, `TypeScript`, and `MoonBit` semantic role enums).

## Example

```mbt check
///|
test "parse, audit, and emit cross-platform tokens" {
  let raw =
    #|{
    #|  "name": "Demo",
    #|  "colors": [
    #|    {
    #|      "group": "accent",
    #|      "tokens": [
    #|        { "name": "primary", "light": "#30714A", "dark": "#78E5A4" },
    #|        { "name": "on_primary", "light": "#FFFFFF", "dark": "#17171A" }
    #|      ]
    #|    }
    #|  ],
    #|  "dimensions": [
    #|    {
    #|      "group": "space",
    #|      "unit": "pt",
    #|      "tokens": [{ "name": "block", "value": 16 }]
    #|    }
    #|  ],
    #|  "contrast_checks": [
    #|    { "fg": "accent.on_primary", "bg": "accent.primary", "mode": "both", "min_ratio": 4.5 }
    #|  ]
    #|}
  let spec = match @tokens.parse_tokens(raw) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  match @tokens.audit_tokens(spec) {
    Ok(results) => inspect(results.length(), content="2")
    Err(errs) => fail(errs.join("; "))
  }
  assert_true(@tokens.emit_css(spec).contains("light-dark(#30714A, #78E5A4)"))
  assert_true(@tokens.emit_swift(spec).contains("enum DemoTokens"))
  assert_true(@tokens.emit_kotlin(spec).contains("fun DemoTheme("))
}
```
