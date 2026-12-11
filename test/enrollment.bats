#!/usr/bin/env bats

setup() {
    sm="$BATS_TEST_DIRNAME/../sm"
    export TEST_GIT
    TEST_GIT=$(command -v git)
    export TEST_ROOT="$BATS_TEST_TMPDIR"
    export SM_REPO_ROOT="$TEST_ROOT/server"
    export TEST_BARE="$SM_REPO_ROOT/demo/repo.git"
    export TEST_AUTH="$SM_REPO_ROOT/authorized_keys"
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
    mkdir -p "$TEST_ROOT/bin" "$HOME"
    printf 'verified host key\n' > "$TEST_ROOT/known hosts"

    cat > "$TEST_ROOT/bin/git" <<'STUB'
#!/usr/bin/env bash
if [[ $1 == -C && $3 == push ]]; then
    [[ $GIT_SSH_COMMAND == *StrictHostKeyChecking=yes* && $GIT_SSH_COMMAND == *IdentitiesOnly=yes* &&
        $4 == ssh://admin@git.example/~/sm-stores/demo.git ]] || exit 90
    [[ -s $TEST_AUTH/sm-publisher && ! -e $TEST_ROOT/reject-push ]] || exit 91
    exec "$TEST_GIT" -C "$2" push "$TEST_BARE" "$5"
fi
exec "$TEST_GIT" "$@"
STUB
    cat > "$TEST_ROOT/bin/ssh" <<'STUB'
#!/usr/bin/env bash
if [[ ${TEST_AUTH_AS_READER:-0} == 1 && $* == *sm-reader@git.example* ]]; then
    command=$(awk -F '"' '/^restrict,command=/ {print $2; exit}' "$TEST_AUTH/sm-reader")
    [[ -n $command ]] || exit 92
    export GIT_TEST_ASSUME_DIFFERENT_OWNER=1
    exec sh -c "$command"
fi
touch "$TEST_ROOT/unexpected-ssh"
exit 92
STUB
    cat > "$TEST_ROOT/bin/id" <<'STUB'
#!/usr/bin/env bash
case "$*" in
    -u) printf '%s\n' "${TEST_REPO_UID:-0}" ;;
    '-u sm-publisher'|'-g sm-publisher')
        [[ ${TEST_CREATE_ACCOUNTS:-0} == 0 || -f $TEST_ROOT/sm-publisher ]] || exit 93
        printf '1001\n'
        ;;
    '-u sm-reader'|'-g sm-reader')
        [[ ${TEST_CREATE_ACCOUNTS:-0} == 0 || -f $TEST_ROOT/sm-reader ]] || exit 93
        printf '1002\n'
        ;;
    *) exit 93 ;;
esac
STUB
    cat > "$TEST_ROOT/bin/useradd" <<'STUB'
#!/usr/bin/env bash
[[ $1 == --create-home && $2 == --user-group && $3 == --shell && $4 == /bin/sh ]] || exit 95
case $5 in
    sm-publisher|sm-reader) touch "$TEST_ROOT/$5" ;;
    *) exit 95 ;;
esac
STUB
    cat > "$TEST_ROOT/bin/chown" <<'STUB'
#!/usr/bin/env bash
[[ $1 == -R && $3 == 1001:1002 ]]
STUB
    cat > "$TEST_ROOT/bin/runuser" <<'STUB'
#!/usr/bin/env bash
[[ $1 == -u && $2 == sm-reader && $3 == -- ]] || exit 94
shift 3
exec "$@"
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

initialize_repo() {
    run "$sm" init repo demo
    [ "$status" -eq 0 ]
}

prepare_admin() {
    run "$sm" init admin --prepare admin@git.example demo "$TEST_ROOT/known hosts" "$TEST_MASTER"
    [ "$status" -eq 0 ]
}

publish_admin() {
    run "$sm" init admin admin@git.example demo "$TEST_ROOT/known hosts" "$TEST_MASTER"
    [ "$status" -eq 0 ]
}

initialize_admin() {
    initialize_repo
    prepare_admin
    run "$sm" repo add-key demo publisher "$SM_STATE_DIR/publisher.pub"
    [ "$status" -eq 0 ]
    publish_admin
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
    "$TEST_GIT" --git-dir="$TEST_BARE" rev-parse main
}

@test "repo init creates an empty bare repository and reuses it" {
    export TEST_CREATE_ACCOUNTS=1
    initialize_repo
    [ -f "$TEST_ROOT/sm-publisher" ]
    [ -f "$TEST_ROOT/sm-reader" ]
    [ "$("$TEST_GIT" --git-dir="$TEST_BARE" rev-parse --is-bare-repository)" = true ]
    [ "$("$TEST_GIT" --git-dir="$TEST_BARE" config core.sharedRepository)" = 0640 ]
    [ "$(stat -c '%a' "$TEST_BARE")" = 2750 ]
    [ ! -e "$SM_STATE_DIR/admin" ]
    initialize_repo
    run env TEST_REPO_UID=1000 "$sm" init repo other
    [ "$status" -eq 1 ]
    [[ $output == *'as root on the Git server'* ]]
}

@test "admin prepares locally and publishes after the repo host authorizes its public key" {
    prepare_admin
    [ ! -e "$TEST_BARE" ]
    [ -s "$SM_STATE_DIR/publisher.pub" ]
    run "$sm" init admin admin@git.example demo "$TEST_ROOT/known hosts" "$TEST_MASTER"
    [ "$status" -eq 1 ]
    [[ $output == *'authorize the publisher key on the repo host'* ]]
    initialize_repo
    run "$sm" repo add-key demo publisher "$SM_STATE_DIR/publisher.pub"
    [ "$status" -eq 0 ]
    publish_admin
    first=$(remote_head)
    publish_admin
    [ "$(remote_head)" = "$first" ]
    [ "$(cat "$PASSWORD_STORE_DIR/.gpg-id")" = "$TEST_MASTER" ]
    [ "$(grep -c receive-pack "$TEST_AUTH/sm-publisher")" -eq 1 ]
    [ ! -e "$TEST_AUTH/sm-reader" ]
    [ ! -e "$TEST_ROOT/unexpected-ssh" ]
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
    [ ! -e "$TEST_AUTH/sm-reader" ]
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

@test "reader access is granted on the repo only after enrollment is published" {
    initialize_admin
    prepare_bundle
    run "$sm" repo add-key demo reader "$bundle/ssh.pub"
    [ "$status" -eq 1 ]
    [[ $output == *'must match an enrollment'* ]]
    mkdir -p "$PASSWORD_STORE_DIR/hosts/web-01"
    printf 'dummy\n' > "$PASSWORD_STORE_DIR/hosts/web-01/entry.gpg"
    "$TEST_GIT" -C "$PASSWORD_STORE_DIR" add hosts
    "$TEST_GIT" -C "$PASSWORD_STORE_DIR" commit -m 'Add dummy ciphertext'
    enroll
    [ "$status" -eq 0 ]
    first=$(remote_head)
    [ "$(cat "$PASSWORD_STORE_DIR/hosts/web-01/.gpg-id")" = "$TEST_MASTER"$'\n'"$TEST_CONSUMER" ]
    [ "$(cat "$PASSWORD_STORE_DIR/hosts/web-01/entry.gpg")" = 'encrypted: dummy' ]
    [ ! -e "$TEST_AUTH/sm-reader" ]
    [ ! -e "$TEST_ROOT/unexpected-ssh" ]
    run "$sm" repo add-key demo reader "$bundle/ssh.pub"
    [ "$status" -eq 0 ]
    grep -E 'restrict,command="git -c safe.directory=[^ ]+ upload-pack .*" ecdsa-sha2-nistp384' \
        "$TEST_AUTH/sm-reader"
    reader_url=ssh://sm-reader@git.example/~/sm-stores/demo.git
    run env TEST_AUTH_AS_READER=1 "$TEST_GIT" ls-remote --exit-code "$reader_url" refs/heads/main
    [ "$status" -eq 0 ]
    [[ $output == "$first"* ]]
    run env TEST_AUTH_AS_READER=1 timeout 8 "$TEST_GIT" -C "$PASSWORD_STORE_DIR" \
        push "$reader_url" HEAD:refs/heads/reader-push
    [ "$status" -eq 1 ]
    run "$TEST_GIT" --git-dir="$TEST_BARE" show-ref --verify --quiet refs/heads/reader-push
    [ "$status" -eq 1 ]
    run "$sm" repo add-key demo reader "$bundle/ssh.pub"
    [ "$status" -eq 0 ]
    [ "$(grep -c upload-pack "$TEST_AUTH/sm-reader")" -eq 1 ]
    run "$sm" repo add-key demo publisher "$bundle/ssh.pub"
    [ "$status" -eq 1 ]
    [[ $output == *'already authorized with different access'* ]]
    enroll
    [ "$status" -eq 0 ]
    [ "$(remote_head)" = "$first" ]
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
    [ ! -e "$TEST_AUTH/sm-reader" ]
}

@test "a rejected push keeps the prepared commit for a retry" {
    initialize_admin
    prepare_bundle
    first=$(remote_head)
    touch "$TEST_ROOT/reject-push"
    enroll
    [ "$status" -eq 1 ]
    [[ $output == *'could not publish enrollment'* ]]
    pending=$("$TEST_GIT" -C "$PASSWORD_STORE_DIR" rev-parse refs/sm/pending/web-01)
    [ "$(remote_head)" = "$first" ]
    run "$sm" repo add-key demo reader "$bundle/ssh.pub"
    [ "$status" -eq 1 ]
    mv "$TEST_ROOT/reject-push" "$TEST_ROOT/previously-rejected"
    enroll
    [ "$status" -eq 0 ]
    [ "$(remote_head)" = "$pending" ]
    [ -z "$("$TEST_GIT" -C "$PASSWORD_STORE_DIR" for-each-ref refs/sm/pending/)" ]
    [ ! -e "$TEST_AUTH/sm-reader" ]
    run "$sm" repo add-key demo reader "$bundle/ssh.pub"
    [ "$status" -eq 0 ]
}

@test "existing unrestricted SSH authorization is rejected rather than duplicated" {
    initialize_admin
    prepare_bundle
    enroll
    [ "$status" -eq 0 ]
    cat "$bundle/ssh.pub" > "$TEST_AUTH/sm-reader"
    run "$sm" repo add-key demo reader "$bundle/ssh.pub"
    [ "$status" -eq 1 ]
    [[ $output == *'already authorized with different access'* ]]
    ! grep -q upload-pack "$TEST_AUTH/sm-reader"
}
