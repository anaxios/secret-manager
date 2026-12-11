#!/usr/bin/env bash
set -euo pipefail
umask 077

case $1 in
    repo)
        install -d -m 755 /run/sshd
        chown git:git /home/git
        install -d -o git -g git -m 700 /home/git/.ssh
        if [[ ! -s /host-key/ssh_host_ecdsa_key ]]; then
            ssh-keygen -q -t ecdsa -b 384 -N '' -f /host-key/ssh_host_ecdsa_key
        fi
        # Docker shares only this public host key with the clients.
        printf 'repo %s\n' "$(ssh-keygen -y -f /host-key/ssh_host_ecdsa_key)" > /trust/.known_hosts
        chmod 644 /trust/.known_hosts
        mv /trust/.known_hosts /trust/known_hosts
        exec /usr/sbin/sshd -D -e -f /etc/ssh/lab_sshd_config
        ;;
    admin|consumer)
        mkdir -p "$GNUPGHOME" "$HOME/.ssh"
        chmod 700 "$GNUPGHOME" "$HOME/.ssh"
        # Disposable keys for unattended lab runs.
        printf '%s\n' batch 'pinentry-mode loopback' 'passphrase sm-lab-only' > "$GNUPGHOME/gpg.conf"
        git config --global user.name 'Secret Manager Lab'
        git config --global user.email 'lab@example.invalid'
        if [[ $1 == admin ]]; then
            if [[ ! -s $HOME/.ssh/admin ]]; then
                ssh-keygen -q -t ecdsa -b 384 -N '' -f "$HOME/.ssh/admin"
            fi
            ssh-keygen -y -f "$HOME/.ssh/admin" > /admin-key/.admin.pub
            chmod 644 /admin-key/.admin.pub
            mv /admin-key/.admin.pub /admin-key/admin.pub
            install -d -m 700 /root/.ssh
            cat > /root/.ssh/config <<'CONFIG'
Host repo
    IdentityFile /state/.ssh/admin
    IdentitiesOnly yes
    StrictHostKeyChecking yes
    UserKnownHostsFile /trust/known_hosts
    BatchMode yes
CONFIG
        fi
        touch /run/sm-ready
        exec sleep infinity
        ;;
    *) exit 2 ;;
esac
