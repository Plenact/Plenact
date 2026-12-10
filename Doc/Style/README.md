# Swift Style References

> **Data-model context — October 24, 2026:** The [current application/data plan](../Strategy/Architecture/Application-Data-Plan.md) supersedes older cloud, ownership and cross-device assumptions below. Model 1.0 is published for iOS/web/Windows; runtime synchronization remains unimplemented. Dated feature/design evidence below retains its original scope.

This directory holds reference material for Plenact's Swift source style and documentation headers.

## Contents

- [`style.swift`](style.swift): the in-repository example for file, type, function, parameter, return, precondition, and postcondition commentary.
- `Style - Coding style templates - GitHub.webloc`: shortcut to an external style-template resource.

## For Developers

Use `style.swift` as the header reference and follow nearby production source for indentation and layout. The workspace-wide documentation convention covers active app sources, tests, and retained legacy Swift files; the template itself remains a reference, not application code.

- **Files:** describe responsibility, important data boundaries, and relevant limitations. Preserve known authorship/creation metadata; do not invent authors, historical dates, legal notices, or unresolved work.
- **Types and extensions:** provide a summary and an `@section Purpose` block describing their role.
- **Functions and initializers:** use `@fcn`, `@brief`, and `@details`. Document actual parameters, results, thrown errors, and meaningful preconditions/postconditions where applicable. Do not imply that a fallback or a test establishes guarantees it does not provide.
- **Computed properties:** use function-style headers to explain the result and any setter effects.
- **Stored properties:** provide concise purpose descriptions, including wrapped state and binding ownership. Local variables need comments only when their role is not clear.
- **Legacy sources:** identify noncompiled status in file headers. Documentation updates do not activate them or change Xcode target membership.

Use comments to explain purpose, contracts, and non-obvious behavior. Avoid comments that merely restate a Swift expression. Preserve existing indentation and formatting when making focused changes.

This directory is not part of the application target. Changes here do not alter runtime behavior unless equivalent changes are made in [`../../Src/`](../../Src/README.md).

## Terminal punctuation

App-authored text blocks and Swift comment/documentation blocks omit a final sentence period.
Keep periods between sentences and preserve ending question marks, exclamation marks, and
ellipses. Treat each documentation field or paragraph as its own block; keep punctuation inside
joined text when more text follows. This convention does not normalize saved user writing,
URLs, filenames, identifiers, version numbers, or other technical data.
