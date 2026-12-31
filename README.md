# GHL.NET

**C# SDK for the GoHighLevel (GHL) API** — 151 strongly-typed clients for the
full GoHighLevel API surface (v2, v3, v4), generated with
[NSwag](https://github.com/RicoSuter/NSwag) from the official
[highlevel-api-docs](https://github.com/GoHighLevel/highlevel-api-docs)
OpenAPI specs. Targets modern .NET **and** .NET Framework / Unity.

[![CI](https://github.com/stuartsmithkh/GHL.NET/actions/workflows/ci.yml/badge.svg)](https://github.com/stuartsmithkh/GHL.NET/actions/workflows/ci.yml)
[![Release](https://github.com/stuartsmithkh/GHL.NET/actions/workflows/release.yml/badge.svg)](https://github.com/stuartsmithkh/GHL.NET/actions/workflows/release.yml)
[![NuGet](https://img.shields.io/nuget/v/GHL.NET.svg)](https://www.nuget.org/packages/GHL.NET)
[![Downloads](https://img.shields.io/nuget/dt/GHL.NET.svg)](https://www.nuget.org/packages/GHL.NET)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![.NET](https://img.shields.io/badge/.NET-net11.0%20%7C%20netstandard2.0-512BD4)](https://dotnet.microsoft.com/download/dotnet/11.0)

## Features

- **Complete API coverage** — one client per spec, covering contacts,
  opportunities, calendars, conversations, campaigns, courses, wallets,
  locations, and 140+ more resources across API v2/v3/v4.
- **Strongly typed** — every DTO carries `[JsonProperty]` attributes matching
  the API's camelCase wire names; every operation has an async method
  (usually with a `CancellationToken` overload).
- **OAuth2 bearer auth built in** — `SetAccessToken` on any client; the token
  is forwarded on every request.
- **Broad compatibility** — `net11.0` for modern .NET, `netstandard2.0` for
  .NET Framework 4.6.1+, Unity, and older runtimes.
- **Always current** — clients are regenerated from the official specs; a CI
  job watches the upstream docs repo and publishes updated packages.

## Namespaces

Each spec lives in its own namespace, so identically-named DTOs never collide:

```
GHL.NET.V2.<Spec>   e.g. GHL.NET.V2.Contacts.ContactsClient
GHL.NET.V3.<Spec>   e.g. GHL.NET.V3.Calendars.CalendarsClient
GHL.NET.V4.<Spec>   e.g. GHL.NET.V4.Courses.CoursesClient
```

## Installation

### nuget.org

```sh
dotnet add package GHL.NET
```

### GitHub Packages

The same package is published to [GitHub Packages](https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-nuget-registry) as well. Package visibility follows this repository's visibility. GitHub Packages requires a personal access token (classic) with `read:packages` for **all** operations, including public packages.

```sh
dotnet nuget add source https://nuget.pkg.github.com/stuartsmithkh/index.json \
  --name github \
  --username <your-github-username> \
  --password <PAT-with-read-packages>

dotnet add package GHL.NET
```

## Usage

```csharp
using GHL.NET.V4.Courses;

using var http = new HttpClient();
var client = new CoursesClient(http);
client.SetAccessToken("your-oauth2-access-token");

var courses = await client.ListCoursesAsync(
    limit: "20",
    cursor: null,
    search: null,
    locationId: "your-location-id",
    version: Version4.V4);
```

Requests serialize with System.Text.Json.

> **Note:** the `Version` enum parameters (e.g. `Version4.V4`, `Version9.V4`)
> are NSwag-generated per-operation enums representing the required
> `Version` header value. They all resolve to `"v4"` for the v4 clients.

## Target frameworks

| Target | Consumers |
|---|---|
| `net11.0` | Modern .NET (Core) |
| `netstandard2.0` | .NET Framework 4.6.1+, Unity, Mono, older runtimes |

The netstandard2.0 build adds a `System.ComponentModel.Annotations` package
reference because NSwag 14 emits `[Required]` attributes that netstandard2.0
lacks.

`smoke-test/` contains a small console app that loads **both** built assets,
verifies every generated client derives from `HighLevelClientBase`, and
instantiates samples from v2/v3/v4:

```powershell
dotnet run --project smoke-test/verify.csproj
```

## How generation works

The generated sources in `Generated/` are checked in, so normal builds are
fast and offline. Client generation is **off by default**; opt in with
`-p:GenerateHighlevelClient=true` (CI does this). When enabled, a build
regenerates **only when `Generated/` is empty**, tracked by a
`.generation-complete` sentinel. The solution builds one inner MSBuild process
per target framework **in parallel**, so generation is serialized through a
lock file (`ensure-generated.ps1`): the first build to arrive generates, the
others wait and skip. A failed generation leaves no sentinel, so the next
build retries.

To regenerate manually (always wipes `Generated/` first):

```powershell
.\regenerate.ps1          # regenerate
.\regenerate.ps1 -Clean   # also wipe the cached specs in obj/ghl-specs
```

The pipeline:

1. `ensure-docs.ps1` clones (or fast-forward updates) the official
   `GoHighLevel/highlevel-api-docs` repo into a local cache
   (`%LOCALAPPDATA%\highlevel-client\highlevel-api-docs` by default; override
   with `-p:HighlevelDocsRoot=<path>` or `-DocsRoot`).
2. `prepare-specs.ps1` copies the specs into `obj/ghl-specs/specs/`, rewrites
   shared `common-schemas.json` refs, and sanitizes upstream spec defects
   (see below).
3. `generate-clients.ps1` runs one NSwag invocation per spec, **8 in
   parallel**, writing to `Generated/<version>/<spec>.cs`.

## Upstream spec defects we work around

GHL's specs contain bugs that make NSwag emit invalid C#. These are repaired
in `prepare-specs.ps1` (not by patching generated code):

| Defect | Symptom | Fix |
|---|---|---|
| `store.json` state-code enums contain duplicates (771 values, 588 unique) | thousands of `CS0102` duplicate enum members | de-duplicate enum arrays |
| Garbage `default` values (string default on a number field, numeric defaults) | invalid C# initializers | strip/repair defaults |
| `calendars` defines `LookBusyConfiguration.lookBusyPercentage` **and** a deprecated `LookBusyPercentage` | `CS0102` duplicate member | drop the deprecated PascalCase copy |
| `clientportal-ai` `MobileCreation` is a bare `oneOf` with inline variants | NJsonSchema bug: references a `MobileCreation2` class it never emits | spec **excluded** from generation (see `$excludedSpecs`) |

## Adding / removing specs

Specs are picked up automatically from the docs repo's `apps/` folder
(`*.json` = v2, `v3/*-v3.json` = v3, `v4/*-v4.json` = v4). To exclude a spec,
add its base name to `$excludedSpecs` in `prepare-specs.ps1`.

## License

[MIT](LICENSE)