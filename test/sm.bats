#!/usr/bin/env bats

setup() {
    sm="$BATS_TEST_DIRNAME/../sm"
    export SM_TEST_ROOT="$BATS_TEST_TMPDIR/project with spaces"
    export PASSWORD_STORE_DIR="$BATS_TEST_TMPDIR/password store"
    export SM_TEST_PASSWORD=$'  dollar$ and "quotes" and \\slashes =  '
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"

    mkdir -p "$SM_TEST_ROOT" "$PASSWORD_STORE_DIR/minecraft" "$BATS_TEST_TMPDIR/bin"
    cd "$SM_TEST_ROOT"

    cat > "$BATS_TEST_TMPDIR/bin/pass" <<'STUB'
#!/usr/bin/env bash
[[ $# == 3 && $1 == show && $2 == -- ]] || exit 90
printf '%s\n' "$3" >> "$SM_TEST_ROOT/pass-calls"
[[ ! ${cws_output+x} ]] || exit 91
case $3 in
    minecraft/rcon) printf '%s\nusername: test\n' "$SM_TEST_PASSWORD" ;;
    slow)
        sleep 2
        printf '%s\n' "$SM_TEST_PASSWORD"
        ;;
    '-other entry=literal#') printf 'second password' ;;
    empty) printf '\nmetadata\n' ;;
    binary) printf 'binary\0secret\n' ;;
    failure)
        printf '%s\n' "$SM_TEST_PASSWORD"
        printf '%s\n' "$SM_TEST_PASSWORD" >&2
        exit 23
        ;;
    *) exit 92 ;;
esac
STUB

    cat > "$BATS_TEST_TMPDIR/bin/docker" <<'STUB'
#!/usr/bin/env bash
printf '%s\0' "$PWD" "$RCON_PASSWORD" "$OTHER_SECRET" "$@" > "$SM_TEST_ROOT/docker-call"
printf '%s' "${TMOUT-}" > "$SM_TEST_ROOT/docker-tmout"
exit "${SM_TEST_DOCKER_STATUS:-0}"
STUB
    chmod +x "$BATS_TEST_TMPDIR/bin/pass" "$BATS_TEST_TMPDIR/bin/docker"
    touch "$PASSWORD_STORE_DIR/minecraft/rcon.gpg"
}

assert_rejected() {
    [ "$status" -eq 1 ]
    [[ $'\n'$output == *$'\n'"sm: $1"* ]]
    [ ! -e docker-call ]
}

@test "loads literal passwords and forwards arguments from the Compose project directory" {
    touch "$PASSWORD_STORE_DIR/-other entry=literal#.gpg"
    printf ' \t# mappings\r\n\r\n \tRCON_PASSWORD \t= minecraft/rcon \t\r\nOTHER_SECRET=-other entry=literal#' > .secrets
    export RCON_PASSWORD=old-value
    export cws_output=inherited-value

    run "$sm" -d --build 'service with spaces' ''

    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ "$RCON_PASSWORD" = old-value ]
    mapfile -d '' -t call < docker-call
    [ "${#call[@]}" -eq 9 ]
    [ "${call[0]}" = "$SM_TEST_ROOT" ]
    [ "${call[1]}" = "$SM_TEST_PASSWORD" ]
    [ "${call[2]}" = 'second password' ]
    [ "${call[3]}" = compose ]
    [ "${call[4]}" = up ]
    [ "${call[5]}" = -d ]
    [ "${call[6]}" = --build ]
    [ "${call[7]}" = 'service with spaces' ]
    [ -z "${call[8]}" ]
    [ "$(<pass-calls)" = $'minecraft/rcon\n-other entry=literal#' ]
}

@test "defaults to docker compose up and propagates Docker's exit status" {
    printf 'RCON_PASSWORD=minecraft/rcon\n' > .secrets
    export SM_TEST_DOCKER_STATUS=42

    run "$sm"

    [ "$status" -eq 42 ]
    mapfile -d '' -t call < docker-call
    [ "${#call[@]}" -eq 5 ]
    [ "${call[3]}" = compose ]
    [ "${call[4]}" = up ]
}

@test "keeps a command-like service name as an argument to compose up" {
    printf 'RCON_PASSWORD=minecraft/rcon\n' > .secrets

    run "$sm" down

    [ "$status" -eq 0 ]
    mapfile -d '' -t call < docker-call
    [ "${#call[@]}" -eq 6 ]
    [ "${call[3]}" = compose ]
    [ "${call[4]}" = up ]
    [ "${call[5]}" = down ]
}

@test "uses the default password store when PASSWORD_STORE_DIR is unset" {
    export HOME="$BATS_TEST_TMPDIR/home"
    mkdir -p "$HOME/.password-store/minecraft"
    touch "$HOME/.password-store/minecraft/rcon.gpg"
    unset PASSWORD_STORE_DIR
    printf 'RCON_PASSWORD=minecraft/rcon\n' > .secrets

    run "$sm"

    [ "$status" -eq 0 ]
    [ -e docker-call ]
}

@test "rejects missing, empty and NUL-containing mapping files" {
    run "$sm"
    assert_rejected 'expected a readable .secrets file'

    printf '# comment only\n\n' > .secrets
    run "$sm"
    assert_rejected '.secrets contains no mappings'

    printf 'RCON_PASSWORD=minecraft/rcon\0\n' > .secrets
    run "$sm"
    assert_rejected '.secrets contains a NUL byte'
    [ ! -e pass-calls ]
}

@test "validates every mapping before calling pass" {
    printf 'RCON_PASSWORD=minecraft/rcon\nmissing-equals\n' > .secrets
    run "$sm"
    assert_rejected '.secrets:2: expected NAME=ENTRY'

    printf 'RCON_PASSWORD=minecraft/rcon\nRCON_PASSWORD=minecraft/rcon\n' > .secrets
    run "$sm"
    assert_rejected '.secrets:2: duplicate variable RCON_PASSWORD'

    printf 'BAD-NAME=minecraft/rcon\n' > .secrets
    run "$sm"
    assert_rejected '.secrets:1: invalid variable name'
    [ ! -e pass-calls ]
}

@test "rejects reserved shell and Docker environment keys" {
    for name in PATH BASH_ENV COMPOSE_FILE DOCKER_HOST cws_output; do
        printf '%s=minecraft/rcon\n' "$name" > .secrets
        run "$sm"
        assert_rejected ".secrets:1: reserved variable name $name"
    done
    [ ! -e pass-calls ]
}

@test "rejects UID and EUID before decrypting any entry" {
    for name in UID EUID; do
        printf 'RCON_PASSWORD=minecraft/rcon\n%s=minecraft/rcon\n' "$name" > .secrets
        run "$sm"
        assert_rejected ".secrets:2: reserved variable name $name"
        [ ! -e pass-calls ]
    done
}

@test "rejects empty, absolute, traversing, and malformed entry paths" {
    for entry in '' /absolute a/../b a/./b a//b trailing/ minecraft/rcon.gpg; do
        printf 'RCON_PASSWORD=%s\n' "$entry" > .secrets
        run "$sm"
        assert_rejected '.secrets:1: invalid password-store entry for RCON_PASSWORD'
    done
    [ ! -e pass-calls ]
}

@test "rejects a missing entry and an existing store directory" {
    for entry in missing minecraft; do
        printf 'RCON_PASSWORD=%s\n' "$entry" > .secrets
        run "$sm"
        assert_rejected '.secrets:1: RCON_PASSWORD: password-store entry is missing'
    done
    [ ! -e pass-calls ]
}

@test "rejects an empty first line and NUL bytes from pass" {
    touch "$PASSWORD_STORE_DIR/empty.gpg" "$PASSWORD_STORE_DIR/binary.gpg"

    printf 'RCON_PASSWORD=empty\n' > .secrets
    run "$sm"
    assert_rejected '.secrets:1: RCON_PASSWORD: password is empty'

    printf 'RCON_PASSWORD=binary\n' > .secrets
    run "$sm"
    assert_rejected '.secrets:1: RCON_PASSWORD: password-store output contains a NUL byte'
}

@test "aborts after a failed lookup even if pass wrote a password" {
    touch "$PASSWORD_STORE_DIR/failure.gpg"
    printf 'RCON_PASSWORD=minecraft/rcon\nOTHER_SECRET=failure\n' > .secrets

    run "$BASH" -x "$sm"

    assert_rejected '.secrets:2: OTHER_SECRET: pass show failed'
    [ "$(<pass-calls)" = $'minecraft/rcon\nfailure' ]
    [[ $output != *"$SM_TEST_PASSWORD"* ]]
}

@test "waits for a slow pass lookup with an inherited TMOUT" {
    touch "$PASSWORD_STORE_DIR/slow.gpg"
    printf 'RCON_PASSWORD=slow\n' > .secrets

    run env TMOUT=1 "$sm"

    [ "$status" -eq 0 ]
    mapfile -d '' -t call < docker-call
    [ "${call[1]}" = "$SM_TEST_PASSWORD" ]
    [ "$(<docker-tmout)" = 1 ]
}

@test "reports missing dependencies before querying the store" {
    mkdir -p "$BATS_TEST_TMPDIR/isolated-bin"
    printf 'RCON_PASSWORD=minecraft/rcon\n' > .secrets

    run env PATH="$BATS_TEST_TMPDIR/isolated-bin" "$BASH" "$sm"
    assert_rejected 'pass was not found on PATH'

    cp "$BATS_TEST_TMPDIR/bin/pass" "$BATS_TEST_TMPDIR/isolated-bin/pass"
    run env PATH="$BATS_TEST_TMPDIR/isolated-bin" "$BASH" "$sm"
    assert_rejected 'docker was not found on PATH'
    [ ! -e pass-calls ]
}

@test "explicit Compose dispatch accepts services named after sm subcommands" {
    printf 'RCON_PASSWORD=minecraft/rcon\n' > .secrets

    run "$sm" -- init repo enroll

    [ "$status" -eq 0 ]
    mapfile -d '' -t call < docker-call
    [ "${#call[@]}" -eq 8 ]
    [ "${call[4]}" = up ]
    [ "${call[5]}" = init ]
    [ "${call[6]}" = repo ]
    [ "${call[7]}" = enroll ]
}
