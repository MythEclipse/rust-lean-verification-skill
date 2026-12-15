# rust-lean-verification-skill

An [Agent Skill](https://agentskills.io) for proving properties of safe Rust functions with
[Lean 4](https://lean-lang.org/) through the [Charon](https://github.com/AeneasVerif/charon)
→ [Aeneas](https://github.com/AeneasVerif/aeneas) pipeline.

Formal verification complements unit/property tests: instead of sampling inputs, the Lean
theorem proves a property for every input satisfying a precondition (e.g. no overflow).

## What's inside

| path | contents |
|---|---|
| `skills/rust-lean-verification/SKILL.md` | the skill: when to use, toolchain install, workflow, proof pattern, pitfalls |
| `skills/rust-lean-verification/references/walkthrough.md` | worked example `mul2_add1` (u32) with generated Lean model and verified theorem |
| `skills/rust-lean-verification/metadata.json` | version pins / upstream references |
| `scripts/install-toolchain.sh` | installs elan + Lean, Charon, Aeneas and the rustup nightly Charon needs |
| `scripts/verify.sh` | repo checks (manifest parses, links resolve, shell syntax) |

## Install the skill

Copy the skill folder into your agent's skills directory, or use the skills CLI:

```bash
npx skills add MythEclipse/rust-lean-verification-skill
```

Manual:

```bash
cp -r skills/rust-lean-verification ~/.hermes/skills/tech-stack/rust-lean-verification
```

## Install the toolchain

```bash
bash scripts/install-toolchain.sh
```

Installs into the user's home: elan toolchain `leanprover/lean4:v4.36.0` (`~/.elan`),
the Aeneas release bundle (`~/.local/share/aeneas-verif`: `aeneas`, `charon`, `charon-driver`,
`backends/lean`), symlinks `~/.local/bin/{aeneas,charon}`, and a rustup toolchain
`nightly-2026-11-25` with `rustc-dev`, `llvm-tools`, `rust-src`, `miri`.

## Verified

Content and commands verified on 2026-12-15 with:

- Lean 4.36.0 (elan 4.5.0), Lean `lake` 5.0.0
- Aeneas `nightly-2026.12.15-b89ab1e`
- Charon `0.1.341` (nightly-2026.12.14)
- rustc `nightly-2026-11-25`

The full pipeline was exercised: `charon cargo --preset=aeneas` → `aeneas -backend lean` →
`lake build` → `Build completed successfully`.

## Upstream

- Lean: <https://lean-lang.org/>
- Charon: <https://github.com/AeneasVerif/charon>
- Aeneas: <https://github.com/AeneasVerif/aeneas>

## License

MIT — see [LICENSE](LICENSE).
