# swift-mask-data

`swift-mask-data` is an independent Swift library for reading, writing, and
manipulating semiconductor mask data. It provides format-specific codecs and a
format-neutral layout/technology IR. It does not own a project lifecycle,
design-flow scheduler, or foundry signoff policy.

## Responsibility

| swift-mask-data owns | swift-mask-data does not own |
|---|---|
| GDSII, OASIS, CIF, LEF, DEF, and DXF codecs | Project/workspace lifecycle |
| Format-neutral `LayoutIR` and `TechIR` | Electrical extraction, LVS equivalence, or foundry signoff policy |
| Exact mask geometry operations and format detection | Tool qualification, approval, or release authorization |

## Xcircuite integration

[`Xcircuite`](https://github.com/1amageek/Xcircuite) is the umbrella runtime
that consumes this package's standard mask-data artifacts at layout, DRC, LVS,
and PEX stage boundaries. `swift-mask-data` remains independently usable and
owns format codecs, mask geometry, and the format-neutral layout/technology IR.

## Boundary with CircuiteFoundation

```mermaid
flowchart LR
  Foundation["CircuiteFoundation\nshared unit/evidence vocabulary"] --> IR["LayoutIR\nformat-neutral geometry"]
  IR --> Codecs["GDSII / OASIS / CIF / LEF / DEF / DXF"]
  IR --> Geometry["MaskGeometry\nboolean + DRC geometry"]
  IR --> Consumers["semiconductor-layout\nother engines"]
```

`LayoutIR.IRLibrary` stores
`CircuiteFoundation.DatabaseUnitScale` directly. Every codec receives or
decodes a validated scale before coordinate conversion, so an unvalidated raw
floating-point scale cannot enter the format-neutral layout model.

## Modules

| Module | Responsibility |
|---|---|
| `LayoutIR` | Shared cells, elements, coordinates, transforms, properties, and units |
| `GDSII` | GDSII Stream reader/writer |
| `OASIS` | OASIS 1.0 reader/writer |
| `CIF` | Caltech Intermediate Form reader/writer |
| `LEF` | Library Exchange Format reader/writer |
| `DEF` | Design Exchange Format reader/writer |
| `DXF` | Drawing Exchange Format reader/writer |
| `TechIR` | Codable technology IR for layers, vias, and rules |
| `FormatDetector` | Input format detection |
| `MaskGeometry` | Boolean, sizing, connectivity, and geometry-level DRC operations |

## Guarantees and boundaries

- All public IR values are `Codable`, `Hashable`, and `Sendable`.
- Format codecs preserve representable standard data and fail with typed errors
  for malformed input.
- `Region.intersection`, `union`, `symmetricDifference`, and `subtracting`
  are throwing exact operations. They reject unsupported non-Manhattan
  geometry instead of silently selecting an approximate kernel.
- Geometry algorithms remain owned by `MaskGeometry`; Foundation only supplies
  cross-package vocabulary and validated unit conversion.

## Build and test

```bash
swift build
swift test
```

The package requires Swift 6.3 or later and macOS 26 or later. See `DESIGN.md`,
`REQUIREMENTS.md`, and `GOAL_STATUS.md` for implementation-agent guidance.

## Public source-floor prerequisite

This snapshot preserves the implementation, tests, and resources at
`83c926044838fe12f579bc9d2526a8e55899fa60`, with the public exact HTTPS
CircuiteFoundation dependency exact `26.1021.1`, released at
`7b5ab9cfcd89eccd04e98fb8355bd8ed4d5596c3`.
It retains the published MIT license for repository-owned code and preserves
existing source, resource, and third-party notices. The license does not grant
rights to external model, compiler, or process artifacts.

The technology schema retains ordered oxide-scoped antenna statements and
qualified cut-layer enclosure arrays. Consumers must apply those exact laws or
refuse them explicitly. The legacy single `enclosure` view returns a value only
for one unqualified declaration. Legacy JSON migrates to the ordered array;
conflicting old/new keys are rejected. New source output uses `enclosures`.
Unsupported conditional enclosure forms and lossy geometry projections remain
explicit failures; retention is not physical-rule or process qualification.
See [Technology Enclosure](Sources/TechIR/TechnologyEnclosure/DESIGN.md),
[Technology Antenna](Sources/TechIR/TechnologyAntenna/DESIGN.md), and
[LEF Codec](Sources/LEF/Codec/DESIGN.md) for the owning contracts.

Qualification is limited to the original native TechIR, LEF, and DEF tests and
subsequent consuming Layout admission controls. It does not qualify all mask
formats, editor/Metal execution, or foundry signoff. No parser implementation,
test assertion, fixture, or runtime limit is changed by this prerequisite.

## Stable dependency successor preparation

This successor preserves public `d23f9afd9c049cf06a12e307e4c26b4dd3ad216d`
implementation, tests, resources, licenses and file modes. Canonical HTTPS
resolution selects CF exact `26.1021.1` at
`7b5ab9cfcd89eccd04e98fb8355bd8ed4d5596c3`. The additive Foundation patch keeps
the original initializer and absent-context coding behavior unchanged.

Prior focused Native TechIR/LEF/DEF evidence is reused only for the unchanged
implementation on its original `26.1021.0` graph; it is not a new runtime result
on this successor graph. The seven original externally gated LEF checks are
not new PDK evidence. See the [package contract](DESIGN.md#stable-dependency-successor-preparation)
for validation scope. Consumers qualify integration on the resolved graph separately.
