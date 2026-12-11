# secret-manager

`sm` loads passwords from [pass](https://www.passwordstore.org/) and runs `docker compose up`. Each Compose project defines its own mappings in a `.secrets` file that contains entry names only. If any lookup fails, `sm` exits before starting Docker Compose.

## Requirements

- GNU Bash 4.4 or later on `PATH`.
- `pass` on `PATH`, with an initialized password store and a GnuPG key that can decrypt the entries.
- Docker with Compose v2 and access to the intended Docker daemon. Run `docker compose version` to check that Compose is available.

## Use with a Compose project

1. Create an entry in your password store if it does not already exist. Enter the password at the prompt.

   ```sh
   pass insert minecraft/rcon
   ```

2. In the Compose project directory, create a file named `.secrets`.

   ```text
   RCON_PASSWORD=minecraft/rcon
   ```

3. Add the environment mapping to the service that needs it. In this example, `minecraft` is an existing service in `compose.yaml`.

   ```yaml
   services:
     minecraft:
       environment:
         RCON_PASSWORD: "${RCON_PASSWORD:?RCON_PASSWORD must be set}"
   ```

4. From the Compose project directory, invoke the executable from your secret-manager checkout.

   ```sh
   /path/to/secret-manager/sm -d
   ```

With no arguments, `sm` runs `docker compose up` in the foreground. Arguments such as `-d --build minecraft` are passed to `up`. If you put `sm` on your `PATH`, use `type -a sm` to check which executable your shell resolves. Screen Message and InterNetNews also use this command name. [Screen Message package](https://packages.debian.org/trixie/sm) · [InterNetNews sm manual](https://manpages.debian.org/trixie/inn2/sm.8.en.html)

Use `sm -- init` or `sm -- enroll` to start a Compose service with a name that also matches an `sm` subcommand. The leading `--` sends the remaining arguments to Compose.

<a id="initialize-a-shared-store-and-enroll-a-host"></a>

## Initialize a shared store and enroll a consumer

The repo server serves the bare repository, the store admin publishes the encrypted store, and each consumer fetches and decrypts its assigned entries. See the [glossary](GLOSSARY.md#roles) for role and access terms.

The enrollment commands use GnuPG 2.2+, Git 2.28+, OpenSSH, GNU coreutils, and `flock`. Use a dedicated server account with Bash, Git, GNU coreutils, `flock`, and standard OpenSSH `~/.ssh/authorized_keys` handling. It must accept the store admin's provisioning SSH identity on port 22, and Git must be on the account's default PATH. Configure the provisioning identity in your SSH configuration or agent. On the host running the store admin role, configure Git's commit author and use an empty `PASSWORD_STORE_DIR`. Set `SM_STATE_DIR` to override `~/.local/state/secret-manager`. Use an absolute path outside the store, with mode `0700` if the directory already exists. The path can contain spaces. OpenSSH configuration syntax prevents the use of double quotes, backslashes, dollar signs, percent signs, and line breaks in this path. Use a separate state directory and GPG keyring on each machine.

1. Verify the server host key independently and save its OpenSSH known-hosts entry in a local file. Run initialization as the store admin and provision the bare repository.

   ```sh
   sm init admin sm-admin@git.example.org production ./verified-known-hosts
   ```

   To use an existing master key, append its full uppercase fingerprint. The secret key must already be in the store admin's GPG keyring. Keep a private backup of the master key and the store admin's `SM_STATE_DIR` so the same identity and store configuration can be restored.

2. From the consumer, generate its identities and export a public bundle. Use a consumer name such as `web-01` to identify the enrollment.

   ```sh
   sm init consumer web-01 ./web-01-bundle
   ```

   Send the bundle directory to the store admin. Verify the independently displayed SSH and GPG fingerprints over a trusted channel.

3. As the store admin, enroll using the two independently verified fingerprints.

   ```sh
   sm enroll web-01 ./web-01-bundle "$verified_ssh_fingerprint" "$verified_gpg_fingerprint"
   ```

   Enrollment publishes the consumer's recipient settings and re-encrypted entries before granting reader access. If publication or access provisioning fails, repeat the same command with the same bundle and fingerprints. Leave the store on a clean `main` until the retry succeeds.

The bare repository is at `sm-stores/production.git` relative to the server account's home. The generated publisher and consumer SSH keys use ECDSA P-384. The consumer's checkout and ongoing publishing, sync, and revocation have separate roadmap milestones. See [the implementation plan](PLAN.md#roadmap-for-multi-host-secret-sharing).

## Mapping rules

- Use one `NAME=ENTRY` mapping per line. Names must be unique shell identifiers. Shell, loader, Docker, Compose, and wrapper control names such as `UID`, `EUID`, `PATH`, `LD_PRELOAD`, `DOCKER_HOST`, `COMPOSE_FILE`, and `cws_*` are reserved.
- Use relative `pass` entry names without the `.gpg` suffix. The store is `$PASSWORD_STORE_DIR` when set to a nonempty value, or `$HOME/.password-store` otherwise.
- Blank lines and whole-line comments beginning with `#` are allowed. Spaces and tabs around each field are trimmed. Entry names are literal, so quotes and inline `#` characters are part of the name.
- `sm` uses the first line of each decrypted entry and preserves its spaces and shell characters. An empty first line or NUL bytes anywhere in the output cause the lookup to fail. Mapped values override inherited values of the same name for Compose, and the calling shell keeps its original environment.

## Versioning

secret-manager follows [Semantic Versioning 2.0.0](https://semver.org/). The first beta is `1.0.0-beta.1`, a pre-release of the planned `1.0.0` stable release.

The public interface includes the `sm` command name, its working-directory and argument-forwarding behavior, the documented `.secrets` format and reserved names, password-store selection and value handling, supported runtime requirements, and exit behavior. The wording of diagnostics and the script’s internal identifiers may change independently of this interface. The first argument now reserves `init`, `enroll`, and `--` for dispatch. Projects passing these tokens directly must use the leading `--` escape, so a stable release adopting this change would require a major bump.

- **Major** releases change the public interface incompatibly. Raising the minimum supported Bash version or rejecting a previously supported mapping for an otherwise compatible project requires a major release. Reset the minor and patch numbers to zero.
- **Minor** releases add backward-compatible functionality or deprecate part of the public interface. Document deprecations and reset the patch number to zero.
- **Patch** releases fix incorrect behavior while preserving the documented public interface.

Use `MAJOR.MINOR.PATCH` without leading zeros. Git tags prefix the version with `v`, as in `v1.0.0`. A pre-release can use a SemVer suffix such as `-rc.1` and sorts before the corresponding stable release. Published versions and release tags are immutable. Release any correction under a new version.

## Security

Use `sm` with trusted project files, service images, and a trusted Docker daemon. The wrapper passes decrypted values in the Compose process environment. When a service receives a value through `environment`, anyone with sufficient Docker API access can inspect it in the container configuration, and the application can expose it in logs. For images that read secrets from files, see [the security notes](SECURITY.md) for the Compose secrets option and its remaining exposure.

## Tests

From the secret-manager checkout, run `shellcheck sm` and `bats test/`. The suite uses Bash, Bats, Git, and the file utilities used by enrollment. It uses dummy values and stubs for `pass`, Docker, GnuPG, and SSH. See [PLAN.md](PLAN.md) for the implementation and verification details.

### Manual Compose smoke test

Use [the example project](examples/compose-smoke/) to check the full path from `pass` to a Docker container. Create a disposable entry at the unused path `secret-manager-smoke-test/value` and enter the literal dummy value `secret-manager-smoke-test` at the prompt.

```sh
pass insert secret-manager-smoke-test/value
cd examples/compose-smoke
../../sm --exit-code-from smoke
```

The container compares the injected value to the dummy value and prints only the result. `sm` returns the service’s exit status. [Docker Compose up](https://docs.docker.com/reference/cli/docker/compose/up/)

Clean up the example containers and network, then remove the disposable entry you created.

```sh
SMOKE_TEST_SECRET=secret-manager-smoke-test docker compose down
pass rm secret-manager-smoke-test/value
```
