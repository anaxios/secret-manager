#!/usr/bin/env bats

setup() {
    sm="$BATS_TEST_DIRNAME/../sm"
    export TEST_GIT
    TEST_GIT=$(command -v git)
    export TEST_ROOT="$BATS_TEST_TMPDIR"
    export TEST_SERVER="$TEST_ROOT/server"
    export SM_STATE_DIR="$TEST_ROOT/admin state"
    export PASSWORD_STORE_DIR="$TEST_ROOT/store"
    export HOME="$TEST_ROOT/home"
    export GIT_CONFIG_NOSYSTEM=1
    export GIT_AUTHOR_NAME=Tester GIT_COMMITTER_NAME=Tester
    export GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_EMAIL=test@example.invalid
    export TEST_MASTER=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
    export TEST_CONSUMER=BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB
    export TEST_SSH="SHA256:$(printf '%043d' 2)"
    export PATH="$TEST_ROOT/bin:$PATH"
    mkdir -p "$TEST_SERVER" "$TEST_ROOT/bin" "$HOME"
    printf 'verified host key\n' > "$TEST_ROOT/known hosts"

    cat > "$TEST_ROOT/bin/git" <<'STUB'
#!/usr/bin/env bash
if [[ $1 == -C && $3 == push ]]; then
    [[ $GIT_SSH_COMMAND == *StrictHostKeyChecking=yes* && $GIT_SSH_COMMAND == *IdentitiesOnly=yes* &&
        $4 == ssh://admin@git.example/~/sm-stores/demo.git ]] || exit 90
    [[ ! -e $TEST_ROOT/reject-push ]] || exit 91
    exec "$TEST_GIT" -C "$2" push "$TEST_SERVER/sm-stores/demo.git" "$5"
fi
exec "$TEST_GIT" "$@"
STUB
    cat > "$TEST_ROOT/bin/ssh" <<'STUB'
#!/usr/bin/env bash
[[ $* == *StrictHostKeyChecking=yes* && ${*: -3} == 'admin@git.example bash -s' ]] || exit 92
script=$(cat)
if [[ $script == *role=consumer* ]]; then
    [[ ! -e $TEST_ROOT/reject-grant ]] || exit 93
    "$TEST_GIT" --git-dir="$TEST_SERVER/sm-stores/demo.git" show main:hosts/web-01/.gpg-id >/dev/null || exit 94
fi
cd "$TEST_SERVER" || exit 95
exec bash -s <<< "$script"
STUB
    cat > "$TEST_ROOT/bin/ssh-keygen" <<'STUB'
#!/usr/bin/env bash
case $1 in
    -q)
        [[ $2 == -t && $3 == ecdsa && $4 == -b && $5 == 384 ]] || exit 96
        touch "${!#}"
        ;;
    -y)
        case $3 in
            */publisher) printf 'ecdsa-sha2-nistp384 %0182d== test\n' 1 ;;
            */consumer-*) printf 'ecdsa-sha2-nistp384 %0182d== test\n' 2 ;;
            *) exit 96 ;;
        esac
        ;;
    -l)
        read -r type key rest < "${!#}"
        [[ $type == ecdsa-sha2-nistp384 ]] || exit 97
        printf '384 SHA256:%043d test (ECDSA)\n' "${key: -3:1}"
        ;;
    *) exit 98 ;;
esac
STUB
    cat > "$TEST_ROOT/bin/gpg" <<'STUB'
#!/usr/bin/env bash
case " $* " in
    *' --list-secret-keys '*)
        fpr=$TEST_MASTER
        [[ ${!#} != *consumer* && ${!#} != "$TEST_CONSUMER" ]] || fpr=$TEST_CONSUMER
        case ${!#} in
            =*) [[ -e $SM_STATE_DIR/gpg-generated || $fpr == "$TEST_MASTER" ]] || exit 2 ;;
        esac
        printf 'sec:\nfpr:::::::::%s:\n' "$fpr"
        ;;
    *' --quick-generate-key '*) touch "$SM_STATE_DIR/gpg-generated" ;;
    *' --export '*) printf 'public %s\n' "${!#}" ;;
    *' --import-options show-only '*)
        read -r visibility fpr < "${!#}"
        case $visibility in
            public) printf 'pub:\nfpr:::::::::%s:\n' "$fpr" ;;
            private) printf 'sec:\nfpr:::::::::%s:\n' "$fpr" ;;
            *) exit 2 ;;
        esac
        ;;
    *' --import '*) printf 'imported\n' >> "$TEST_ROOT/imports" ;;
    *' --decrypt '*)
        [[ ! -e $TEST_ROOT/reject-decrypt ]] || exit 96
        cat -- "${!#}"
        ;;
    *' --encrypt '*) sed 's/^/encrypted: /' ;;
    *) exit 99 ;;
esac
STUB
    chmod +x "$TEST_ROOT/bin/"*
}

initialize_admin() {
    run "$sm" init admin admin@git.example demo "$TEST_ROOT/known hosts" "$TEST_MASTER"
    [ "$status" -eq 0 ]
}

prepare_bundle() {
    bundle="$TEST_ROOT/public bundle"
    run env SM_STATE_DIR="$TEST_ROOT/consumer state" "$sm" init consumer web-01 "$bundle"
    [ "$status" -eq 0 ]
    [[ $output == *"$TEST_SSH"* && $output == *"$TEST_CONSUMER"* ]]
}

enroll() {
    run "$sm" enroll web-01 "$bundle" "$TEST_SSH" "$TEST_CONSUMER"
}

remote_head() {
    "$TEST_GIT" --git-dir="$TEST_SERVER/sm-stores/demo.git" rev-parse main
}

@test "admin init provisions a single restricted publisher and retries without new keys or commits" {
    initialize_admin
    first=$(remote_head)
    initialize_admin
    [ "$(remote_head)" = "$first" ]
    [ "$(cat "$PASSWORD_STORE_DIR/.gpg-id")" = "$TEST_MASTER" ]
    [ "$(grep -c git-receive-pack "$TEST_SERVER/.ssh/authorized_keys")" -eq 1 ]
    run "$sm" init admin admin@git.example different "$TEST_ROOT/known hosts" "$TEST_MASTER"
    [ "$status" -eq 1 ]
    [[ $output == *'conflict'* ]]
}

@test "consumer init exports public keys and reuses its identities" {
    prepare_bundle
    [ "$(cat "$bundle/host")" = web-01 ]
    [ "$(cat "$bundle/gpg.asc")" = "public $TEST_CONSUMER" ]
    [ ! -e "$bundle/consumer-web-01" ]
    run env SM_STATE_DIR="$TEST_ROOT/consumer state" "$sm" init consumer web-01 "$TEST_ROOT/new bundle"
    [ "$status" -eq 0 ]
    diff -r "$bundle" "$TEST_ROOT/new bundle"
}

@test "consumer identities cannot be enrolled for more than one host" {
    initialize_admin
    prepare_bundle
    enroll
    [ "$status" -eq 0 ]
    printf 'web-02\n' > "$bundle/host"
    run "$sm" enroll web-02 "$bundle" "$TEST_SSH" "$TEST_CONSUMER"
    [ "$status" -eq 1 ]
    [[ $output == *'already enrolled for another host'* ]]
    [ ! -e "$PASSWORD_STORE_DIR/hosts/web-02" ]
}

@test "enrollment rejects invalid host labels, mismatched fingerprints, and secret key bundles before import" {
    initialize_admin
    prepare_bundle
    run "$sm" enroll ../web-01 "$bundle" "$TEST_SSH" "$TEST_CONSUMER"
    [ "$status" -eq 1 ]
    [[ $output == *'hostname or repository label'* ]]
    run "$sm" enroll web-01 "$bundle" SHA256:incorrect "$TEST_CONSUMER"
    [ "$status" -eq 1 ]
    [[ $output == *'SSH fingerprint mismatch'* ]]
    run "$sm" enroll web-01 "$bundle" "$TEST_SSH" CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC
    [ "$status" -eq 1 ]
    [[ $output == *'GPG fingerprint mismatch'* ]]
    printf 'private %s\n' "$TEST_CONSUMER" > "$bundle/gpg.asc"
    enroll
    [ "$status" -eq 1 ]
    [[ $output == *'GPG fingerprint mismatch'* ]]
    [ ! -e "$TEST_ROOT/imports" ]
    ! grep -q git-upload-pack "$TEST_SERVER/.ssh/authorized_keys"
}

@test "enrollment requires an ECDSA P-384 SSH key" {
    initialize_admin
    prepare_bundle
    printf 'ssh-ed25519 %068d test\n' 2 > "$bundle/ssh.pub"
    enroll
    [ "$status" -eq 1 ]
    [[ $output == *'expected an ECDSA P-384 SSH public key'* ]]
    [ ! -e "$TEST_ROOT/imports" ]
}

@test "enrollment publishes ciphertext and a fetch-only key once" {
    initialize_admin
    prepare_bundle
    mkdir -p "$PASSWORD_STORE_DIR/hosts/web-01"
    printf 'dummy\n' > "$PASSWORD_STORE_DIR/hosts/web-01/entry.gpg"
    "$TEST_GIT" -C "$PASSWORD_STORE_DIR" add hosts
    "$TEST_GIT" -C "$PASSWORD_STORE_DIR" commit -m 'Add dummy ciphertext'
    enroll
    [ "$status" -eq 0 ]
    first=$(remote_head)
    [ "$(cat "$PASSWORD_STORE_DIR/hosts/web-01/.gpg-id")" = "$TEST_MASTER"$'\n'"$TEST_CONSUMER" ]
    [ "$(cat "$PASSWORD_STORE_DIR/hosts/web-01/entry.gpg")" = 'encrypted: dummy' ]
    grep -F 'restrict,command="git-upload-pack '\''sm-stores/demo.git'\''" ecdsa-sha2-nistp384' \
        "$TEST_SERVER/.ssh/authorized_keys"
    enroll
    [ "$status" -eq 0 ]
    [ "$(remote_head)" = "$first" ]
    [ "$(grep -c git-upload-pack "$TEST_SERVER/.ssh/authorized_keys")" -eq 1 ]
}

@test "re-encryption failure leaves the working tree and remote untouched" {
    initialize_admin
    prepare_bundle
    mkdir -p "$PASSWORD_STORE_DIR/hosts/web-01"
    printf 'dummy\n' > "$PASSWORD_STORE_DIR/hosts/web-01/entry.gpg"
    "$TEST_GIT" -C "$PASSWORD_STORE_DIR" add hosts
    "$TEST_GIT" -C "$PASSWORD_STORE_DIR" commit -m 'Add dummy ciphertext'
    first=$(remote_head)
    touch "$TEST_ROOT/reject-decrypt"
    enroll
    [ "$status" -eq 1 ]
    [[ $output == *'could not re-encrypt'* ]]
    [ "$(cat "$PASSWORD_STORE_DIR/hosts/web-01/entry.gpg")" = dummy ]
    [ -z "$("$TEST_GIT" -C "$PASSWORD_STORE_DIR" status --porcelain)" ]
    [ "$(remote_head)" = "$first" ]
    ! grep -q git-upload-pack "$TEST_SERVER/.ssh/authorized_keys"
}

@test "rejected push and interrupted grant retry the same prepared commit" {
    initialize_admin
    prepare_bundle
    first=$(remote_head)
    touch "$TEST_ROOT/reject-push"
    enroll
    [ "$status" -eq 1 ]
    [[ $output == *'could not publish enrollment'* ]]
    pending=$("$TEST_GIT" -C "$PASSWORD_STORE_DIR" rev-parse refs/sm/pending/web-01)
    [ "$(remote_head)" = "$first" ]
    ! grep -q git-upload-pack "$TEST_SERVER/.ssh/authorized_keys"
    mv "$TEST_ROOT/reject-push" "$TEST_ROOT/reject-grant"
    enroll
    [ "$status" -eq 1 ]
    [[ $output == *'SSH access grant is pending'* ]]
    [ "$(remote_head)" = "$pending" ]
    ! grep -q git-upload-pack "$TEST_SERVER/.ssh/authorized_keys"
    mv "$TEST_ROOT/reject-grant" "$TEST_ROOT/previously-rejected"
    enroll
    [ "$status" -eq 0 ]
    [ "$(remote_head)" = "$pending" ]
    [ -z "$("$TEST_GIT" -C "$PASSWORD_STORE_DIR" for-each-ref refs/sm/pending/)" ]
}

@test "existing unrestricted SSH authorization is rejected rather than duplicated" {
    initialize_admin
    prepare_bundle
    cat "$bundle/ssh.pub" >> "$TEST_SERVER/.ssh/authorized_keys"
    enroll
    [ "$status" -eq 1 ]
    [[ $output == *'SSH access grant is pending'* ]]
    ! grep -q git-upload-pack "$TEST_SERVER/.ssh/authorized_keys"
}
