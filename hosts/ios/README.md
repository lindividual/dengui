# iOS packaging scaffold

`build-app.sh` is the stable downstream build entry. It owns the steps that are
framework facts rather than application policy: generating a temporary
`foreign_library` entry package with machine-local iOS cc-flags, locating the
artifact reported by `moon build --output-json`, compiling the portable MoonBit
runtime subset, linking the Apple host, and writing the `.app` bundle.

Applications provide only their composition root and optional platform bridge
files:

```bash
path/to/dengui/hosts/ios/build-app.sh \
  --root "$PWD" \
  --entry app/ios-entry \
  --module myapp \
  --bundle-id com.example.myapp \
  --app-name MyApp \
  --output dist/ios \
  --sdk simulator \
  --backend semantic \
  --swift app/ios/Bridge.swift \
  --bridge-header app/ios/bridge.h
```

`--entry` may be a package directory or one `.mbt` file. In package mode the
scaffold copies non-test `.mbt` files and reads the package's imports; in
single-file mode pass them as `--entry-imports 'dengui/core,dengui/shell,myapp/main'`.
The source entry should stay machine-independent: do not check in a temporary
iOS package or SDK-local `cc-flags`.

When dengui is a nested workspace member, declare the workspace and dependency
explicitly. A root `moon.work` typically contains both members:

```text
members = [
  "app",
  "vendor/dengui",
]
```

and the application module's `moon.mod` imports `dengui@0.1.0`. Artifact paths
then include the application module namespace; the scaffold does not guess them
because it consumes the JSON artifact path emitted by `moon build`.

`--sdk device` selects the device target triple/sysroot. The bundle still needs
the application's normal Apple signing step before installation. MoonBit build
failure stops the script before Swift linking, preventing stale-object false
successes.

`examples/ios-minimal/build.sh` is the smallest in-repo invocation of this
contract; `hosts/ios/build.sh` is the demo convenience wrapper.
