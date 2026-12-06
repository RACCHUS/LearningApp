# ANA-203 — Simulations started and finished

**Status:** Built 2026-12-04 (migration `20261213010000`). Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §7, ANA-203.

Which simulations do people start, and do they finish them? This is a section of the **Usage & discovery** tab of `/admin/analytics` ([ANA-108](ANA_108_ADMIN_SURFACES.md)). Finishing one is activity. It is never evidence of learning.

## What is recorded

Two [product events](ANA_101_PRODUCT_EVENT_DICTIONARY.md), under the same rules as every other: a permanent, eligible account that opted in. A guest's practice leaves nothing, also when the guest signs in before closing the simulation.

| Event | When |
|---|---|
| `simulation_started` | A simulation opens (`SimulationScreen`), or could not be loaded |
| `simulation_ended`, `completed` | The person reached its end. For the practice workbook: it was checked, whatever the result |
| `simulation_ended`, `left` | It was closed before the end |
| `simulation_ended`, `failed` | It did not load, or stopped working |

Closing the browser tab records no ending, so more are started than ended. That is unknown, not a failure.

## What cannot get through

The simulation tells the app's `SimulationSession` only that it ended. The server accepts a simulation from a fixed list and one of three outcomes, and refuses any other key. There is no way to send a score, a choice or a typed value.

Nothing that decides mastery, readiness or a review date reads `analytics.product_events`. That holds for every tier (T0 to T3) of the [simulation framework](../product/simulation/SIMULATION_VIRTUAL_LEARNING_FRAMEWORK.md): a scored simulation would need its own server-checked path, which does not exist.

## The figures

People who opted in, in the chosen period. The rules for small groups are those of [ANA-108](ANA_108_ADMIN_SURFACES.md#rules-for-every-figure).

| Figure | Counts |
|---|---|
| Started | `simulation_started`, by simulation |
| Ended | `simulation_ended`, by outcome |
| Finished, by simulation | `simulation_ended` with `completed` |
| Share finished | Finished ÷ started. Needs 20 people |

## Adding a simulation

Add it to `SimulationActivityRegistry`, `ProductEvent` and, in a new migration, `analytics.product_event_value_allowed` and `analytics.simulation_runs`. `test/services/product_event_contract_test.dart` fails until the first three match. A simulation in an isolated frame reports through `SimulationSession` like the others; its messages never become events.

## Before simulations are switched on

They are off in the released app. `ENABLE_SIMULATION_PREVIEW` is a build flag, and the `learning.simulations` switch is not connected to it. The open items are in [the Phase 0 note](../product/simulation/SIMULATION_PHASE_0_DESIGN.md). The Excel practice opened as a simulation still works on samples, not on the person's own file; the [workbook check](../product/EXCEL_WORKBOOK_CHECK.md) in the Excel lesson is separate, and is live.

## Tests

`supabase/tests/ana_203_simulations_test.sql`, `test/widgets/simulation/simulation_telemetry_test.dart`, the simulations group of `test/services/product_telemetry_test.dart`, and the report tests of ANA-108.
