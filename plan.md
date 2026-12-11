# secret-manager implementation plan

`sm` is the secret-manager Bash wrapper that loads `pass` entries into Docker Compose. It requires GNU Bash 4.4 or later. Bash 4.4 supports waiting on the most recent process substitution via its PID, which lets the wrapper detect a failed `pass` lookup even if it wrote output. The script uses `#!/usr/bin/env bash` and checks `BASH_VERSINFO` early so an older Bash on `PATH` produces a clear error. The wrapper uses Bash builtins and calls `pass` and Docker Compose v2. [Bash 4.4 release changes](https://gitea.psi.ch/pmodules/bash/src/commit/0c302634b8813f739b25fdb32501e8c085c12564/CHANGES-4.4)

Run `sm` from the Docker Compose project directory for `docker compose up`. Run `sm -d --build minecraft` to pass flags and service names to `up`. Keep the working directory so Compose discovers the project as usual.

Debian packages Screen Message and InterNetNews tools that also use the name `sm`. Run `type -a sm` to check shell resolution. If another command has the same name, invoke this wrapper by its full path while staying in the Docker Compose project directory. [Screen Message package](https://packages.debian.org/trixie/sm) · [InterNetNews sm manual](https://manpages.debian.org/trixie/inn2/sm.8.en.html)

## Project configuration

The working directory’s `.secrets` maps environment variable names to password-store entries.

```text
# .secrets
RCON_PASSWORD=minecraft/rcon
```

Split at the first `=` and trim surrounding spaces and tabs from both fields. Allow blank lines and whole-line comments beginning with `#`, and accept LF, CRLF, and a final line without a newline. Treat paths literally. Require variable names that match `[A-Za-z_][A-Za-z0-9_]*` and relative entry names without the `.gpg` suffix, empty path components, or `.` and `..` components. Reject duplicate names, NUL bytes, malformed lines, and missing, unreadable, or empty mapping files.

Add the variable to each Compose service that needs it.

```yaml
services:
  minecraft:
    environment:
      RCON_PASSWORD: "${RCON_PASSWORD:?RCON_PASSWORD must be set}"
```

The required-value expression fails when the variable is unset or empty. Values in the Compose process environment take precedence over `.env` for interpolation. [Docker Compose interpolation](https://docs.docker.com/compose/how-tos/environment-variables/variable-interpolation/)

## Implementation

The first argument is the dispatch key for future subcommands. Register named handlers in `cws_dispatch` before its fallback. The fallback passes the entire argument list to the existing Compose startup handler.

1. Disable xtrace and automatic export before reading any passwords. Read `.secrets` with Bash’s `IFS= read -r -d ''` so a successful read signals a NUL delimiter and EOF retains the text. Split the snapshot into lines with Bash parameter expansion and use arrays to hold the names, paths, and line numbers. Validate all mappings before looking up passwords. Reject names beginning with the wrapper’s reserved `cws_` prefix and read-only Bash variables such as `UID` and `EUID`. Reject keys that could affect shell state, executable loading, or Docker and Compose configuration, including `BASH_ENV`, `PATH`, `LD_PRELOAD`, `DOCKER_HOST`, and `COMPOSE_FILE`.
2. Resolve the external `pass` and `docker` executables with `type -P` before exporting values. For each mapping, check that the entry’s `.gpg` file exists under `${PASSWORD_STORE_DIR:-$HOME/.password-store}`. This prevents `pass show` from returning a directory listing as a password. [Upstream `pass show` implementation](https://git.zx2c4.com/password-store/tree/src/password-store.sh#n1076)
3. Run `pass show -- "$entry"` through Bash process substitution. Open its output on a dedicated file descriptor, save the producer PID from `$!` immediately, and read with `IFS= read -r -d ''` so Bash detects NUL instead of dropping it during command substitution. Set `TMOUT=0` for this read so an inherited timeout cannot interrupt decryption. Close the descriptor and check the producer’s status with `wait "$pid"`. After a successful lookup, take the first line with parameter expansion using LF as the separator. Preserve spaces and shell metacharacters and discard later lines, which may contain notes. Reject empty passwords and NUL-containing output. On failure, report the mapping line and variable name to stderr and skip Compose. Keep captured output out of diagnostics.
4. After all lookups succeed, use Bash’s builtin `export` with each quoted `name=value` assignment. Check every export for failure before running Docker. Mapped values replace inherited values of the same name. Run `exec "$docker_path" compose up "$@"` to preserve Compose’s exit status and signal handling. The caller’s shell keeps its original environment. [GNU Bash reference manual](https://www.gnu.org/software/bash/manual/bash.html)
5. Keep decrypted values in memory and out of generated files, operating-system command-line arguments, and wrapper logs. Use trusted project mappings because the keys control Docker’s environment. Values passed into containers can be visible through Docker inspection or resolved Compose configuration. [Docker guidance on container environment variables](https://docs.docker.com/compose/how-tos/environment-variables/set-environment-variables/)

## Verification

Run `bash -n sm` and `bats test/` from the checkout. The [Bats suite](test/sm.bats) uses dummy entries and stubs to check argument forwarding, working directory, password handling, inherited values, malformed mappings, missing dependencies, store lookup failures, and Docker exit status. It verifies that a lookup that emits output and then fails prevents Docker from starting and keeps the dummy value out of diagnostics under xtrace.

The suite has passed under Bash 4.4.12 and 5.2.15, and a separate check verified that Bash 4.3 reports the version requirement. The [manual Compose smoke test](README.md#manual-compose-smoke-test) uses a disposable `pass` entry and checks the expected value inside the container without printing it.

## Roadmap for multi-host secret sharing

Expand `sm` to manage an encrypted password store shared across hosts.

- **Admin machine** holds the master GPG private key, manages recipients, and publishes updates.
- **Git server** hosts a bare repository and distributes the encrypted store over SSH. It needs no GPG private keys.
- **Consumer hosts** pull the store and decrypt only the secrets assigned to them.

### Host access

Each consumer generates its own SSH and GPG keys locally. The SSH identity can fetch from the designated bare repository through `git-upload-pack`. The admin uses a separate publisher identity to push updates. [Git pack protocol](https://git-scm.com/docs/gitprotocol-pack)

The host’s GPG public key is added as a recipient for its own `pass` directory. For example, `hosts/web-01/` lists the master key and the `web-01` key, while `hosts/db-01/` lists the master key and the `db-01` key. Each directory explicitly includes the master key so the admin can recover its contents. [Password Store manual](https://manpages.opensuse.org/Leap-15.6/password-store/pass.1.en.html)

With one shared bare repository, every consumer can fetch the encrypted files, entry names, and history exposed by that repository. Per-directory GPG recipients limit which secret values each host can decrypt. Use separate bare repositories per host or trust group if entry names and history also need to be isolated.

### Commands

| Command | Responsibility |
| --- | --- |
| `sm init repo REPO` | Create the bare repository and publisher and reader accounts on the Git server. |
| `sm init admin` | Prepare the admin store and publisher key, then publish once the repo operator grants access. |
| `sm init consumer` | Create consumer identities and export a public enrollment bundle. |
| `sm enroll HOST` | Verify the public bundle, configure the host directory’s recipients, and publish the enrollment. |
| `sm repo add-key` | Grant publisher or fetch-only SSH access on the Git server. |
| `sm sync` | Planned. Fetch updates into the consumer’s local store. |
| `sm revoke HOST` | Planned. Remove the host’s Git access and exclude its key from future encryption. |

Dispatch subcommands by the first argument. When no subcommand matches, forward all arguments to Compose startup. Use a leading `--` to forward a service named `init`, `repo`, or `enroll`.

### First milestone: initialize the store and enroll one host

The initialization and enrollment commands use ECDSA P-384 for publisher and consumer SSH identities. See the [README](README.md#initialize-a-shared-store-and-enroll-a-host) for invocation and prerequisites.

1. **Initialize on the Git server.** `sm init repo` creates the bare repository. The publisher account owns it and the reader group has read access. The repo operator configures OpenSSH to use the root-owned authorization files. Each managed key is restricted to Git receive or upload for its designated repository.
2. **Initialize on the admin machine.** `sm init admin --prepare` creates the local store, configures the master recipient, and exports the publisher public key. The repo operator authorizes that key. The admin reruns initialization without `--prepare` to publish the initial commit over Git SSH.
3. **Prepare and enroll the consumer.** `sm init consumer` exports its hostname and public keys. `sm enroll HOST` verifies the bundle and both fingerprints, updates `hosts/HOST/.gpg-id`, re-encrypts existing entries, and publishes the enrollment. The repo operator then uses `sm repo add-key` to grant fetch access. A reader key must match a published enrollment.
4. **Recover from interruptions.** Serialize enrollment for the store. Stage recipient and ciphertext changes together and publish with a fast-forward push. If publication fails, keep the prepared commit for retry. If SSH authorization fails after publication, retry the grant on the repo host. If an existing host presents a different fingerprint, stop and require an explicit key replacement workflow.

Verify the milestone with Bats, an isolated bare Git repository, and stubbed GPG, SSH, account management, `pass`, and Docker. Cover separate setup, repeated runs, fingerprint mismatches, failed re-encryption, rejected pushes, repo-host authorization after publication, and Compose argument forwarding.

### Revocation and rotation

A compromised host can retain its private keys, old ciphertext, and any plaintext it already read. Remove its SSH access and GPG recipient, then rotate the affected credentials and publish the replacements for the remaining recipients.

### One operator interface

Extend `sm` to cover the workflow from initial setup through deployment and revocation. The current workflow uses `sm` for repo, admin, and consumer setup and for SSH key grants. The repo operator configures OpenSSH, and consumers use Git for their initial checkout and subsequent pulls until `sm sync` is available.

- Set up the admin and consumer identities through `sm`. Handle GPG key generation or import, fingerprint display and verification, and public-key export and import for enrollment. Keep private keys on their designated machines and support secure backup and recovery of the master key.
- Manage password entries and recipient assignments through `sm`, including adding, updating, and removing secrets, re-encrypting affected entries when recipients change, and publishing and syncing updates.
- Deploy and manage Compose workloads through `sm`, including loading the required secrets and forwarding workload arguments to Compose.
