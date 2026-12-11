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
