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

Use `sm -- init`, `sm -- repo`, or `sm -- enroll` to start a Compose service with a name that also matches an `sm` subcommand. The leading `--` sends the remaining arguments to Compose.

## Initialize a shared store and enroll a host

Run repo setup and key grants on the Git server. Run store setup and enrollment on the admin host. Transfer the publisher public key and each consumer's public bundle between hosts. The admin connects to the server through Git SSH as `sm-publisher`.

The shared-store commands use GnuPG 2.2+, Git 2.28+, OpenSSH, GNU coreutils, and `flock`. The Linux Git server also needs `useradd` and `runuser`. Configure Git's commit author on the admin host and start with an empty `PASSWORD_STORE_DIR`. Use a separate GPG keyring and private `SM_STATE_DIR` on each host. The state directory defaults to `~/.local/state/secret-manager`. Set an absolute path outside the store with mode `0700` if you provide an existing directory.

1. On the Git server, run as root to create the bare repository and its dedicated `sm-publisher` and `sm-reader` accounts.

   ```sh
   sm init repo production
   ```

   Add this block at the end of your OpenSSH server configuration. Substitute the path printed by `sm init repo` if you set `SM_REPO_ROOT`.

   ```sshconfig
   Match User sm-publisher,sm-reader
       AuthorizedKeysFile /srv/sm-stores/authorized_keys/%u
       AuthorizedKeysCommand none
       TrustedUserCAKeys none
       AuthenticationMethods publickey
       PasswordAuthentication no
       KbdInteractiveAuthentication no
       DisableForwarding yes
       PermitTTY no
       PermitUserRC no
   ```

   Validate the configuration with `sshd -t` and reload SSH. The server must accept public-key authentication for the dedicated accounts on port 22. On Debian, keep the default global `UsePAM yes` for the password-locked accounts created by `sm init repo`.

2. On the admin host, verify the server host key independently and save it as an OpenSSH known-hosts file. Prepare the local store. Append a full uppercase GPG fingerprint to use a secret key already imported into the admin keyring.

   ```sh
   sm init admin --prepare sm-publisher@git.example.org production ./verified-known-hosts
   ```

   Transfer the displayed `publisher.pub` to the repo operator and verify its fingerprint. On the Git server, authorize it as root.

   ```sh
   sm repo add-key production publisher ./publisher.pub
   ```

   On the admin host, rerun the command without `--prepare` to push the initial commit. Back up the master key and admin state securely.

   ```sh
   sm init admin sm-publisher@git.example.org production ./verified-known-hosts
   ```

3. On a consumer, generate a public bundle.

   ```sh
   sm init consumer web-01 ./web-01-bundle
   ```

   Send the bundle to the admin and verify the displayed SSH and GPG fingerprints over a trusted channel. On the admin host, publish the enrollment.

   ```sh
   sm enroll web-01 ./web-01-bundle "$verified_ssh_fingerprint" "$verified_gpg_fingerprint"
   ```

4. On the Git server, grant fetch access as root using the consumer's `ssh.pub`. The key must match an enrollment published to `main`.

   ```sh
   sm repo add-key production reader ./web-01-bundle/ssh.pub
   ```

5. On the consumer, save the verified server host key and configure SSH to use the consumer identity. For example, add this to `~/.ssh/config`, adjusting the paths if needed.

   ```sshconfig
   Host production-reader
       HostName git.example.org
       User sm-reader
       IdentityFile ~/.local/state/secret-manager/consumer-web-01
       IdentitiesOnly yes
       UserKnownHostsFile ~/verified-known-hosts
       StrictHostKeyChecking yes
   ```

   Clone into an empty password-store directory. To fetch later changes, run `git pull --ff-only` in that checkout.

   ```sh
   git clone 'ssh://production-reader/~/sm-stores/production.git' "${PASSWORD_STORE_DIR:-$HOME/.password-store}"
   ```

Publisher and consumer SSH keys use ECDSA P-384. If the enrollment push fails, retry the same `sm enroll` command with the same bundle and fingerprints. Keep the admin store on a clean `main` until the retry succeeds. If granting access fails after publication, retry `sm repo add-key` on the Git server.

The previous workflow provisioned the server through the admin's SSH login. Existing stores keep their target and keys. Moving an existing store to the new repo accounts requires coordinating a repository and SSH configuration migration with the repo operator.

## Mapping rules

- Use one `NAME=ENTRY` mapping per line. Names must be unique shell identifiers. Shell, loader, Docker, Compose, and wrapper control names such as `UID`, `EUID`, `PATH`, `LD_PRELOAD`, `DOCKER_HOST`, `COMPOSE_FILE`, and `cws_*` are reserved.
- Use relative `pass` entry names without the `.gpg` suffix. The store is `$PASSWORD_STORE_DIR` when set to a nonempty value, or `$HOME/.password-store` otherwise.
- Blank lines and whole-line comments beginning with `#` are allowed. Spaces and tabs around each field are trimmed. Entry names are literal, so quotes and inline `#` characters are part of the name.
- `sm` uses the first line of each decrypted entry and preserves its spaces and shell characters. An empty first line or NUL bytes anywhere in the output cause the lookup to fail. Mapped values override inherited values of the same name for Compose, and the calling shell keeps its original environment.

## Versioning

secret-manager follows [Semantic Versioning 2.0.0](https://semver.org/). The first beta is `1.0.0-beta.1`, a pre-release of the planned `1.0.0` stable release.

The public interface includes the `sm` command name, its working-directory and argument-forwarding behavior, the documented `.secrets` format and reserved names, password-store selection and value handling, supported runtime requirements, and exit behavior. The wording of diagnostics and the script’s internal identifiers may change independently of this interface. The first argument reserves `init`, `repo`, `enroll`, and `--` for dispatch. Projects passing these tokens directly must use the leading `--` escape. Moving repository provisioning and SSH grants into repo-host commands also changes the shared-store interface. A stable release adopting these changes would require a major bump.

- **Major** releases change the public interface incompatibly. Raising the minimum supported Bash version or rejecting a previously supported mapping for an otherwise compatible project requires a major release. Reset the minor and patch numbers to zero.
- **Minor** releases add backward-compatible functionality or deprecate part of the public interface. Document deprecations and reset the patch number to zero.
- **Patch** releases fix incorrect behavior while preserving the documented public interface.

Use `MAJOR.MINOR.PATCH` without leading zeros. Git tags prefix the version with `v`, as in `v1.0.0`. A pre-release can use a SemVer suffix such as `-rc.1` and sorts before the corresponding stable release. Published versions and release tags are immutable. Release any correction under a new version.

## Security

Use `sm` with trusted project files, service images, and a trusted Docker daemon. The wrapper passes decrypted values in the Compose process environment. When a service receives a value through `environment`, anyone with sufficient Docker API access can inspect it in the container configuration, and the application can expose it in logs. For images that read secrets from files, see [the security notes](security.md) for the Compose secrets option and its remaining exposure.

## Tests

From the secret-manager checkout, run `shellcheck sm` and `bats test/`. The suite uses Bash, Bats, Git, and the file utilities used by enrollment. It uses dummy values and stubs for `pass`, Docker, GnuPG, and SSH. See [plan.md](plan.md) for the implementation and verification details.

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
