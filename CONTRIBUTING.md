# Contributing

By submitting a contribution, you confirm your right to license it under
[the package license](LICENSE.txt).

Use a Conventional Commit pull request title and follow [.swift-format](.swift-format).
Review the [release reference](Documentation/Reference/Release.md) before
changing compatibility, requirements or release inputs. Report security
issues through the [private reporting route](https://github.com/swift-library/.github/blob/master/SECURITY.md).

## Local validation

```sh
swift build -Xswiftc -warnings-as-errors
swift test
swift build -c release -Xswiftc -warnings-as-errors
swift format lint --strict --configuration .swift-format --recursive Package.swift Sources Tests
actionlint .github/workflows/*.yml
git diff --check
```

On macOS, validate both DocC catalogs with fresh symbol graphs.

```sh
docc_work=$(mktemp -d)
mkdir "$docc_work/graphs"
swift build -Xswiftc -emit-symbol-graph \
  -Xswiftc -emit-symbol-graph-dir -Xswiftc "$docc_work/graphs" \
  -Xswiftc -emit-extension-block-symbols

for target in PaletteCore PaletteQuantizer; do
  symbols="$docc_work/${target}-symbols"
  mkdir "$symbols"
  cp "$docc_work/graphs/${target}.symbols.json" "$symbols/"
  find "$docc_work/graphs" -name "${target}@*.symbols.json" -exec cp {} "$symbols/" \;
  xcrun docc convert --warnings-as-errors "Sources/${target}/${target}.docc" \
    --additional-symbol-graph-dir "$symbols" \
    --fallback-display-name "${target}" --fallback-bundle-identifier "${target}" \
    --fallback-bundle-version "$(cat VERSION)" --output-path "$docc_work/${target}.doccarchive"
done
```

[Package validation](.github/swift-package.json) declares the compiler,
platforms and documentation targets. The required checks are
`policy / policy` and `validate / result`.
