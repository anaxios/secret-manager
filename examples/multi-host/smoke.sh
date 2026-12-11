#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

docker compose up --build --wait
docker compose exec -T admin sm init admin git@repo demo /trust/known_hosts

# Seed both entries under the master key. Enrollment re-encrypts them for each host.
docker compose exec -T admin bash -s <<'ADMIN'
set -euo pipefail
for host in web-01 db-01; do
    if [[ ! -f $PASSWORD_STORE_DIR/hosts/$host/check.gpg ]]; then
        printf 'lab-%s\n' "$host" | pass insert -m "hosts/$host/check"
    fi
done
ADMIN

hosts=('consumer-one web-01 db-01' 'consumer-two db-01 web-01')
for spec in "${hosts[@]}"; do
    read -r service host _ <<< "$spec"

    # Generate a fresh public export on each run, using the same saved identities.
    bundle=$(docker compose exec -T "$service" mktemp -d /bundles/export.XXXXXXXX)
    docker compose exec -T "$service" sm init consumer "$host" "$bundle/identity" > /dev/null
    docker compose exec -T admin bash -s -- "$host" "$bundle/identity" <<'ENROLL'
set -euo pipefail
host=$1
bundle=$2
# The lab trusts its shared volume. Real enrollments verify fingerprints separately.
ssh_output=$(ssh-keygen -l -E sha256 -f "$bundle/ssh.pub")
read -r _ ssh_fingerprint _ <<< "$ssh_output"
gpg_output=$(gpg --batch --with-colons --show-keys "$bundle/gpg.asc")
gpg_fingerprint=$(awk -F: '$1 == "fpr" && !seen++ { print $10 }' <<< "$gpg_output")
sm enroll "$host" "$bundle" "$ssh_fingerprint" "$gpg_fingerprint"
ENROLL
    docker compose exec -T "$service" rm -r -- "$bundle"
done

for spec in "${hosts[@]}"; do
    read -r service host other <<< "$spec"
    docker compose exec -T "$service" bash -s -- "$host" "$other" <<'VERIFY'
set -euo pipefail
host=$1
other=$2
export GIT_SSH_COMMAND="ssh -F /dev/null -o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=/trust/known_hosts -i $SM_STATE_DIR/consumer-$host"
remote=ssh://git@repo/~/sm-stores/demo.git
if [[ -d $PASSWORD_STORE_DIR/.git ]]; then
    git -C "$PASSWORD_STORE_DIR" pull --ff-only
else
    git clone "$remote" "$PASSWORD_STORE_DIR"
fi
git -C "$PASSWORD_STORE_DIR" config core.sshCommand "$GIT_SSH_COMMAND"

[[ $(pass show "hosts/$host/check") == "lab-$host" ]]
[[ -s $PASSWORD_STORE_DIR/hosts/$other/check.gpg ]]
if pass show "hosts/$other/check" >/dev/null 2>&1; then
    printf '%s could decrypt the other host entry\n' "$host" >&2
    exit 1
fi
ref="refs/heads/write-test-$host"
if git -C "$PASSWORD_STORE_DIR" push origin "HEAD:$ref" > /tmp/push-test.log 2>&1; then
    printf '%s could push to the bare repository\n' "$host" >&2
    exit 1
fi
if git ls-remote --exit-code "$remote" "$ref" >/dev/null; then
    printf '%s push test created a remote branch\n' "$host" >&2
    exit 1
else
    [[ $? -eq 2 ]]
fi
printf '%s fetched and decrypted its own entry. Cross-host decryption and push were denied.\n' "$host"
VERIFY
done
