# Changelog

All notable changes to this project are documented in this file.
Versions follow [SemVer](https://semver.org).

## [2.0.0] - 2026-12-31

**Breaking:** clients now serialize with System.Text.Json instead of
Newtonsoft.Json (NSwag's experimental `JsonLibrary=SystemTextJson`).

- The `Newtonsoft.Json` package dependency is removed; consumers no longer
  receive it transitively.
- netstandard2.0 consumers get an explicit `System.Text.Json` package
  reference (net11.0 ships it in the runtime).
- Enums serialize as strings via `JsonStringEnumConverter`.
- The smoke test now round-trips a DTO through the STJ serializer on both
  target assets (wire-name and enum-string checks).

## [1.0.0] - 2026-12-31

Initial release.

- 151 generated API clients (45 v2, 53 v3, 53 v4) from the official
  [highlevel-api-docs](https://github.com/GoHighLevel/highlevel-api-docs)
  OpenAPI specs, generated with NSwag 14.
- `HighLevelClientBase` with OAuth2 bearer-token support.
- Multi-targets `net11.0` and `netstandard2.0` (.NET Framework 4.6.1+, Unity).