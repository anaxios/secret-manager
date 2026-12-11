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

## Mapping rules

- Use one `NAME=ENTRY` mapping per line. Names must be unique shell identifiers. Shell, loader, Docker, Compose, and wrapper control names such as `UID`, `EUID`, `PATH`, `LD_PRELOAD`, `DOCKER_HOST`, `COMPOSE_FILE`, and `cws_*` are reserved.
- Use relative `pass` entry names without the `.gpg` suffix. The store is `$PASSWORD_STORE_DIR` when set to a nonempty value, or `$HOME/.password-store` otherwise.
- Blank lines and whole-line comments beginning with `#` are allowed. Spaces and tabs around each field are trimmed. Entry names are literal, so quotes and inline `#` characters are part of the name.
- `sm` uses the first line of each decrypted entry and preserves its spaces and shell characters. An empty first line or NUL bytes anywhere in the output cause the lookup to fail. Mapped values override inherited values of the same name for Compose, and the calling shell keeps its original environment.

## Versioning

secret-manager follows [Semantic Versioning 2.0.0](https://semver.org/). The first beta is `1.0.0-beta.1`, a pre-release of the planned `1.0.0` stable release.

The public interface includes the `sm` command name, its working-directory and argument-forwarding behavior, the documented `.secrets` format and reserved names, password-store selection and value handling, supported runtime requirements, and exit behavior. The wording of diagnostics and the script’s internal identifiers may change independently of this interface.

- **Major** releases change the public interface incompatibly. Raising the minimum supported Bash version or rejecting a previously supported mapping for an otherwise compatible project requires a major release. Reset the minor and patch numbers to zero.
- **Minor** releases add backward-compatible functionality or deprecate part of the public interface. Document deprecations and reset the patch number to zero.
- **Patch** releases fix incorrect behavior while preserving the documented public interface.

Use `MAJOR.MINOR.PATCH` without leading zeros. Git tags prefix the version with `v`, as in `v1.0.0`. A pre-release can use a SemVer suffix such as `-rc.1` and sorts before the corresponding stable release. Published versions and release tags are immutable. Release any correction under a new version.

## Security

Use `sm` with trusted project files, service images, and a trusted Docker daemon. The wrapper passes decrypted values in the Compose process environment. When a service receives a value through `environment`, anyone with sufficient Docker API access can inspect it in the container configuration, and the application can expose it in logs. For images that read secrets from files, see [the security notes](security.md) for the Compose secrets option and its remaining exposure.

## Tests

From the secret-manager checkout, run `bats test/`. The suite uses stub `pass` and `docker` commands with dummy values, so it needs only Bash and Bats. See [plan.md](plan.md) for the implementation and verification details.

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
