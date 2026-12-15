# Worked Walkthrough: mul2_add1 (u32)

Verified 2026-12-15 with Lean 4.36.0 / Aeneas nightly-2026.12.15-b89ab1e / Charon 0.1.341.
Mirrors Aeneas's own tutorial (`tests/lean/BaseTutorial.lean`, `tests/src/tutorial/src/lib.rs`).

## 1. Rust crate

```toml
# Cargo.toml
[package]
name = "demo"
version = "0.1.0"
edition = "2021"
```

```rust
// src/lib.rs
pub fn mul2_add1(x: u32) -> u32 {
    (x + x) + 1
}
```

Run `cargo build` — the function is ordinary safe Rust and still compiles/runs normally.

## 2. Charon extraction

From the crate root (where `Cargo.toml` lives):

```bash
charon cargo --preset=aeneas
```

Produces `demo.llbc` next to `Cargo.toml` — MIR of the crate plus its dependencies.

## 3. Aeneas translation to Lean

```bash
aeneas -backend lean demo.llbc -dest lean -split-files
# writes lean/Funs.lean and lean/Types.lean
```

Without `-split-files` the same input yields a single `lean/Demo.lean`.

The generated model (verified output, unchanged except whitespace):

```lean
namespace demo

/-- [demo::mul2_add1]:
    Source: 'src/lib.rs', lines 1:0-1:47
    Visibility: public -/
def mul2_add1 (x : Std.U32) : Result Std.U32 := do
  let i ← x + x
  i + 1#u32

end demo
```

Note: bounded machine integers (`Std.U32`), and a `Result` because `+` can overflow.
`let i ← ...` is `bind`: it stops and returns `fail` if the step overflows.

## 4. Lean package wiring

With `-split-files` the generated `Funs.lean` has `public import Demo.Types`, so the files must
live at the module paths the crate name implies:

```
proj/
  lean-toolchain          # copied from ~/.local/share/aeneas-verif/backends/lean/lean-toolchain
  lakefile.lean
  Demo.lean               # import Demo.Funs / import Demo.Types
  Demo/Types.lean         # generated
  Demo/Funs.lean          # generated
  Proofs.lean             # hand-written
```

```lean
-- lakefile.lean
import Lake
open Lake DSL

require aeneas from "/home/<user>/.local/share/aeneas-verif/backends/lean"

package «proj» {}

@[default_target] lean_lib Demo
@[default_target] lean_lib Proofs
```

`lean-toolchain` currently reads `leanprover/lean4:v4.36.0`.

Then, once per project:

```bash
lake update         # clones mathlib4 v4.36.0 + deps (~4.5 GB)
lake exe cache get  # prebuilt mathlib oleans (~7 GB)
```

Without `lake exe cache get`, `lake build` compiles mathlib from source for hours.

## 5. Theorem and proof

```lean
import Demo.Funs
open Aeneas Aeneas.Std Result ControlFlow Error

namespace demo

theorem mul2_add1_spec (x : U32) (h : 2 * x.val + 1 ≤ U32.max) :
    mul2_add1 x ⦃ y => y.val = 2 * x.val + 1 ⦄ := by
  unfold mul2_add1
  step as ⟨ x1 ⟩
  step as ⟨ x2 ⟩
  grind

end demo
```

Also verified: the `Int`-coercion form of the postcondition compiles too.

```lean
theorem mul2_add1_spec_int (x : U32) (h : 2 * x.val + 1 ≤ U32.max) :
    mul2_add1 x ⦃ y => ↑y = 2 * ↑x + (1 : Int) ⦄ := by
  unfold mul2_add1
  step as ⟨ x1 ⟩
  step as ⟨ x2 ⟩
  grind
```

Reading of each tactic:

- `unfold mul2_add1` — reveal the `do`-block body.
- `step as ⟨ x1 ⟩` — apply the stdlib spec for `U32` addition (already tagged `@[step]`);
  discharges the no-overflow precondition from `h`, introduces the output `x1`.
- `grind` — automated arithmetic procedure that finishes the goal.

`step with U32.add_spec as ⟨ x1 ⟩` is the explicit form, needed only if the spec was not tagged.

## 6. Build and check

```bash
lake build     # equivalent of cargo for Lean; proves the theorem
cargo run      # Rust binary still works as before
```

Observed success output:

```
✔ [3618/3620] Built Proofs (1.0s)
Build completed successfully (3620 jobs).
```

## 7. Meaning of the result

`mul2_add1_spec` says: for every `u32` value `x` with `2x + 1 ≤ 2^32 - 1` (so neither `x + x`
nor the `+ 1` overflows), the Rust function terminates and returns exactly `2x + 1`. That is a
single mathematical statement covering all such inputs — not a sample.

## Recursive functions (extra)

Generated recursive functions carry `partial_fixpoint`. To prove `f x = ok y` for all valid inputs
you also prove termination:

```lean
theorem i32_id_spec (x : I32) (h : 0 ≤ x.val) : i32_id x ⦃ x' => x' = x ⦄ := by
  unfold i32_id
  if hx : x = 0#i32 then simp_all
  else
    simp [hx]
    step as ⟨ x1 ⟩   -- x - 1
    step             -- recursive call
    step as ⟨ x2 ⟩   -- + 1
    grind
termination_by x.val.toNat
decreasing_by
  simp_wf
  grind
```

(Not exercised in the 2026-12-15 verification run.)

## Upstream references

- Lean: https://lean-lang.org/
- Charon: https://github.com/AeneasVerif/charon
- Aeneas: https://github.com/AeneasVerif/aeneas
- Tutorial source: https://github.com/AeneasVerif/aeneas/blob/main/tests/lean/BaseTutorial.lean
- Releases: https://github.com/AeneasVerif/aeneas/releases
- Lean install: https://raw.githubusercontent.com/leanprover/elan/master/elan-init.sh
