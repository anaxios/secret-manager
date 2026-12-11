# Multi-host secret-manager lab

Run this example from a checkout that includes `sm init` and `sm enroll`. It requires Docker with Compose v2. The images install Git, OpenSSH, Bash, and the system utilities needed for provisioning. The admin and consumer images also install GnuPG and `pass`.

| Service | Role |
| --- | --- |
| `repo` | Runs OpenSSH and hosts the bare Git repository. |
| `admin` | Holds the master GPG key, provisions Git access, and publishes encrypted entries. |
| `consumer-one` | Enrolls as `web-01` with its own SSH and GPG keys. |
| `consumer-two` | Enrolls as `db-01` with its own SSH and GPG keys. |

From this directory, run the smoke test.

```sh
bash smoke.sh
```

It builds and starts the four hosts, enrolls both consumers, and verifies that each can fetch and decrypt its own dummy entry. It also checks that each consumer is denied decryption of the other entry and that its attempted push creates no branch on the server. The script can be rerun with the same lab volumes.

To start the hosts without enrolling them, use `docker compose up --build --wait`. To inspect the roles after a smoke test, open a shell in any service.

```sh
docker compose exec repo bash
docker compose exec admin bash
docker compose exec consumer-one bash
docker compose exec consumer-two bash
```

The repo lives at `/home/git/sm-stores/demo.git` in `repo`. The admin store and each consumer checkout live at `/state/store` in separate volumes. For example, in the two consumer shells you can run `pass show hosts/web-01/check` and `pass show hosts/db-01/check`, respectively.

No ports are published on the host. The lab uses a shared volume for public enrollment bundles and disposable credentials for unattended tests. Use dummy values only. For a real enrollment, follow the fingerprint verification procedure in the [project README](../../README.md#initialize-a-shared-store-and-enroll-a-host).

Use `docker compose down` to stop the lab and keep its volumes. Use `docker compose down -v` to discard the lab keys, store, and checkouts.
