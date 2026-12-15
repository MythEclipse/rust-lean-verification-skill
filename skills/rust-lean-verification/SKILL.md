---
name: rust-lean-verification
description: Prove Rust functions correct with Charon, Aeneas and Lean.
version: 0.2.0
author: Hermes Agent
license: MIT
platforms: [linux, macos]
metadata:
  hermes:
    tags: [rust, lean, formal-verification, aeneas, charon, proof]
    related_skills: [rust-testing]
---

# Rust → Charon → Aeneas → Lean Verification

Prove universal properties of safe Rust functions: Rust is extracted to LLBC by Charon,
translated to a pure Lean model by Aeneas, and a Lean theorem shows the model returns the
expected value for every input satisfying a precondition (e.g. no overflow). Complements
`rust-testing` (unit/property tests); this is a proof over all inputs, not sampling.

## When to Use

- A Rust function must be proven correct for all inputs (overflow bounds, arithmetic identities, crypto helpers)
- `cargo test` / proptest cannot cover the input space (e.g. `u64`: 2^63 checks at 1 ns ≈ 292 years)
- You want a machine-checked no-overflow guarantee for a specific function
- Don't use for: unsafe code, concurrency, or generic types with `&mut` (unsupported by Aeneas today); normal unit/property tests stay in `rust-testing`

## Toolchain (verified 2026-12-15)

| component | version | install location |
|---|---|---|
| Lean | `leanprover/lean4:v4.36.0` (via elan 4.5) | `~/.elan/toolchains/leanprover--lean4---v4.36.0` |
| Aeneas | `nightly-2026.12.15-b89ab1e` | `~/.local/share/aeneas-verif/aeneas` |
| Charon | `0.1.341` (nightly-2026.12.14) | `~/.local/share/aeneas-verif/charon` (+ `charon-driver`) |
| rustc for Charon | `nightly-2026-11-25` + `rustc-dev`, `llvm-tools`, `rust-src`, `miri` | `~/.rustup` |

### Install

```bash
# 1. elan + Lean 4.36.0 (adds ~/.elan/bin to PATH via ~/.profile / ~/.zprofile)
curl -sSf https://elan.lean-lang.org/elan-init.sh | sh -s -- -y --default-toolchain none
~/.elan/bin/elan default leanprover/lean4:v4.36.0

# 2. Aeneas release tarball: bundles aeneas, charon, charon-driver, rust-toolchain, backends/lean
curl -fsSL -o /tmp/aeneas.tar.gz \
  https://github.com/AeneasVerif/aeneas/releases/download/nightly-2026.12.15-b89ab1e/aeneas-linux-x86_64.tar.gz
mkdir -p ~/.local/share/aeneas-verif
tar xzf /tmp/aeneas.tar.gz -C ~/.local/share/aeneas-verif
ln -sf ~/.local/share/aeneas-verif/aeneas ~/.local/bin/aeneas
ln -sf ~/.local/share/aeneas-verif/charon ~/.local/bin/charon

# 3. rustup nightly Charon requires (the channel/components are listed in
#    ~/.local/share/aeneas-verif/rust-toolchain)
rustup toolchain install nightly-2026-11-25 --profile minimal \
  --component rustc-dev --component llvm-tools --component rust-src --component miri
```

- **No OCaml/opam needed** — the Aeneas release tarball is a prebuilt binary. Building from
  source (`make setup-charon` + `make`) is only needed for Aeneas development itself.
- Charon needs **rustup** (not distro rustc): without it `charon cargo` panics
  `Can't find rustup`.
- Symlinks are fine: `charon` resolves `charon-driver` next to its real path.
- `elan-init.sh` puts `~/.elan/bin` in `~/.profile`; zsh uses `~/.zprofile` — check `which lake`.

## Workflow

```bash
# 1. Rust crate (cargo crate named demo)
#    src/lib.rs: pub fn mul2_add1(x: u32) -> u32 { (x + x) + 1 }

# 2. Extract to LLBC — run inside the crate
charon cargo --preset=aeneas            # writes demo.llbc next to Cargo.toml

# 3a. One Lean file: demo.llbc -> lean/Demo.lean
aeneas -backend lean demo.llbc -dest lean

# 3b-or split: lean/Funs.lean + lean/Types.lean (Funs imports Demo.Types)
aeneas -backend lean demo.llbc -dest lean -split-files

# 4. Lean package: lean-toolchain = copy of ~/.local/share/aeneas-verif/backends/lean/lean-toolchain
#    lakefile.lean:
#      import Lake
#      open Lake DSL
#      require aeneas from "/home/<user>/.local/share/aeneas-verif/backends/lean"
#      package «proj» {}
#      @[default_target] lean_lib Demo
#      @[default_target] lean_lib Proofs

lake update          # clones mathlib4 v4.36.0 + deps (~4.5 GB source)
lake exe cache get   # prebuilt mathlib oleans (~7 GB); without it mathlib compiles for hours
lake build           # checks the proof
```

Project layout when using `-split-files`: crate `demo` yields `namespace demo` and modules
`Demo.Types` / `Demo.Funs`, so place them as `Demo/Types.lean` and `Demo/Funs.lean`, and add a
root `Demo.lean` (`import Demo.Funs` + `import Demo.Types`) — Lake fails with
`no such file or directory ... Demo.lean` otherwise.

## Proof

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

Verified: `lake build` → `✔ Built Proofs` / `Build completed successfully`. Both forms of the
postcondition compile: `y.val = 2 * x.val + 1` and `↑y = 2 * ↑x + (1 : Int)`.

The generated model is `Result`-based because Rust arithmetic can overflow:

```lean
namespace demo
def mul2_add1 (x : Std.U32) : Result Std.U32 := do
  let i ← x + x
  i + 1#u32
```

## Proof Pattern (Aeneas Lean backend)

- Aeneas models fallible Rust as `Result T` (`ok` / `fail` / `div`). The triple `f x ⦃ y => P y ⦄`
  asserts the call succeeds (no overflow/panic) AND postcondition `P`. Proving it also proves no
  failure; if the no-overflow condition cannot be discharged, `step` leaves the side condition as
  a subgoal — strengthen the theorem hypothesis instead of `sorry`-ing it.
- `unfold f` exposes the body; `step as ⟨ v ⟩` applies the matching stdlib spec (e.g.
  `U32.add_spec`), proves its overflow precondition from context, and names the result; `grind`
  finishes linear arithmetic.
- Mark reusable theorems `@[step]` so later proofs pick them up automatically.
- Generated recursive functions get `partial_fixpoint`; proving `f x = ok y` proves termination.
  Add `termination_by x.val.toNat` + `decreasing_by simp_wf; grind` for recursive proofs.
- Coerce machine ints with `x.val` (or `↑x`); compare against `U32.max` etc. Write inequalities as
  `<` / `≤`, not `>`, so `simp`/`grind` rewrite them.
- `-split-files` emits `FunsExternal_Template.lean` when stdlib models are needed; hand-write the
  models in `FunsExternal.lean` (only the `_Template` file is regenerated).

## Pitfalls

- **Mathlib is the expensive part**: `lake update` clones ~4.5 GB and `lake exe cache get`
  downloads ~7 GB of oleans. Budget ~11 GB disk and run `lake exe cache get` before `lake build`.
- **Don't edit generated files**: `Funs.lean` / `Types.lean` (or `Demo.lean`) are overwritten on
  every `aeneas` run — proofs go in a separate `Proofs.lean`.
- **Module names come from the crate name**: crate `demo` → `namespace demo`, module prefix `Demo.`
  (capitalized). A crate containing `-` needs checking — pick a name that is a valid Lean identifier.
- **`-split-files` needs a root `Demo.lean`** for `lean_lib Demo` (see Workflow).
- **Version skew**: Charon and Aeneas must match (`charon-pin` in the Aeneas repo). The Aeneas
  release tarball ships a matching charon, so use that pair.
- **Distro Rust breaks Charon**: Charon needs a rustup-managed toolchain pinned in its
  `rust-toolchain` file; a distro `cargo`/`rustc` (no rustup) fails with `Can't find rustup`.
- **`lean-toolchain` mismatch**: copy it from `aeneas/backends/lean/lean-toolchain`.
- **Unsupported subset**: unsafe, concurrency, `return` in nested loops, and generic instantiation
  with `&mut` fail in Aeneas.
- **Names may be qualified**: check with `#check mul2_add1` after generation.

## Verification

- `lake build` exit code 0
- No `sorry` / `admit` in the proof file
- `cargo run` still executes the Rust function
- Re-running steps 2–3 after a Rust change and re-running `lake build` still passes

Full worked walkthrough: `references/walkthrough.md`.
