# secret-manager contributor checklist

- [ ] Add or update corresponding Bats tests in `test/` for every feature, fix, or other change to `sm`. Test the expected behavior and relevant failure paths. Use dummy credentials and stub `pass` and `docker` so the suite runs independently of local secrets and Docker.
- [ ] Keep `sm` compatible with the Bash minimum documented in `README.md` and enforced by the script. Check compatibility at that minimum when introducing Bash features.
- [ ] Update `README.md`, `plan.md`, and `security.md` as applicable when a change affects documented usage, implementation, or security behavior.
- [ ] Run `shellcheck sm` and `bats test/` from the repository root. Both must pass before a change is complete.
