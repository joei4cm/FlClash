# Ablation isolation failure (Task 1, first wave)

Several cloud replicates pushed `StatusChip` commits onto the **shared**
condition branches (`cursor/ablation-cond-a-78f9`, `cursor/ablation-cond-c-78f9`)
instead of unique per-replicate branches. Later replicates then reported the
same SHA rather than implementing independently.

## Recorded

- C3 (`bc-9570d0b0…`) → `a862bbc0` on cond-c — treated as the only independent C in wave 1
- C1 / C2 → same SHA; marked `contaminated: true`
- A shared tip briefly at `50781624` / later `dbdd4d36` — shared-branch sample only

## Mitigation

Condition A/C tips force-reset to pre-StatusChip commits. Wave 2 relaunches with
mandatory unique branch names and an explicit ban on pushing to `ablation-cond-*`.
