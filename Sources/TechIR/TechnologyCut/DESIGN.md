# Technology Cut

## Purpose and Scope

Own the cut rules that depend on neighboring cuts or on wide metal.
Parent: [TechIR](../DESIGN.md). No children.

## Responsibilities and Boundaries

Retain the declared conditions and values in microns. Codecs own syntax. Physical consumers own the
geometry and the rule application; a consumer that cannot apply a retained rule must refuse it.

## Contracts and Invariants

`IRTechAdjacentCutSpacing` belongs to a cut layer. A cut with at least `adjacentCutCount` other cuts closer
than `within` needs `spacing` to its neighbors. The rule adds to the unconditional spacing of the layer,
which stays in its own field, so neither statement replaces the other in any source order. The LEF
standard permits one such rule for each cut layer and two, three or four adjacent cuts.

`IRTechWideMetalCutRule` belongs to a routing layer. A via that touches metal wider than `width` needs
`minimumCount` cuts. `within` states which cuts count together. `connection` limits the rule to vias from
above or from below; its absence means both. Rules are ordered and may repeat.

`IRTechMinimumCutRule` between two named conductor layers is an independent older value without a width
condition. It is never made from a wide-metal rule.

## Verification and Change Impact

[LEFConditionalCutRuleTests](../../../Tests/LEFTests/LEFConditionalCutRuleTests.swift) owns source, writer,
JSON and TechIR retention, statement order, and the refusal of malformed and unsupported forms.
