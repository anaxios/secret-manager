# secret-manager contributor checklist

## Checks

Run these commands from the repository root. Both must pass before a change is complete.

```sh
shellcheck sm
bats test/
```

## GitHub workflow

GitHub's `origin` remote accepts agent pushes to topic branches. Changes to the protected `master` branch go through pull requests.

In agent workspaces that provide `.ssh/codex_project`, use that identity for `origin`. Use the repository-local `core.sshCommand` when it is already configured. If setup is needed, install a copy of the key outside the checkout with permissions `0600` and configure Git locally to use it with `IdentitiesOnly=yes` and strict GitHub host-key checking. Keep the private key out of commits, logs, and pull requests. Run `git ls-remote --symref origin HEAD` to verify authenticated read access and confirm the default branch. [GitHub SSH host keys](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints)

- [ ] Fetch `origin` and start a topic branch from the current `origin/master` for new work. Preserve any existing work in the checkout.
- [ ] Commit only the files intended for the change. After the [checks](#checks) pass, push the topic branch to `origin` and open a pull request targeting `master`. Include a summary and the checks you ran.
- [ ] Leave the protected branch to GitHub's pull request merge process. Follow the repository's required checks and reviews.

## Change checklist

- [ ] Use ECDSA with the NIST P-384 curve for secret-manager SSH keys in code, tests, and examples. Generate these keys with `ssh-keygen -t ecdsa -b 384`. Ed25519 is deprecated for secret-manager SSH keys.
- [ ] Use uppercase names with the lowercase `.md` extension for Markdown files.
- [ ] Add or update corresponding Bats tests in `test/` for every feature, fix, or other change to `sm`. Test the expected behavior and relevant failure paths. Use dummy credentials and stub `pass` and `docker` so the suite runs independently of local secrets and Docker.
- [ ] Keep `sm` compatible with the Bash minimum documented in `README.md` and enforced by the script. Check compatibility at that minimum when introducing Bash features.
- [ ] Use [GLOSSARY.md](GLOSSARY.md) for domain terms in docs and examples. Define new domain terms in the glossary. Use category headings and term headings with a definition under each term. Keep the glossary to categories, terms, and definitions.
- [ ] Update `README.md`, `PLAN.md`, and `SECURITY.md` as applicable when a change affects documented usage, implementation, or security behavior.
- [ ] Assess every change against the [public interface and SemVer policy](README.md#versioning). For a release, choose the highest version bump required by the included changes, document deprecations or breaking changes, and use a new version and tag. Leave published versions and tags intact.
