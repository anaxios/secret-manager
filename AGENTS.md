# secret-manager contributor checklist

- [ ] Add or update corresponding Bats tests in `test/` for every feature, fix, or other change to `sm`. Test the expected behavior and relevant failure paths. Use dummy credentials and stub `pass` and `docker` so the suite runs independently of local secrets and Docker.
- [ ] Keep `sm` compatible with the Bash minimum documented in `README.md` and enforced by the script. Check compatibility at that minimum when introducing Bash features.
- [ ] Update `README.md`, `plan.md`, and `security.md` as applicable when a change affects documented usage, implementation, or security behavior.
- [ ] Assess every change against the [public interface and SemVer policy](README.md#versioning). For a release, choose the highest version bump required by the included changes, document deprecations or breaking changes, and use a new version and tag. Leave published versions and tags intact.
- [ ] Run `shellcheck sm` and `bats test/` from the repository root. Both must pass before a change is complete.
