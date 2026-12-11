# Manual multi-host lab

Four containers exercise three roles. The `repo` service runs the repo server, `admin` runs the store admin, and `consumer-one` and `consumer-two` run independent consumers. From this directory, build the shared image and start the containers.

```sh
docker compose up -d --build
```

Open a shell in the container for the role you want to try.

```sh
docker compose exec repo bash
docker compose exec admin bash
docker compose exec consumer-one bash
docker compose exec consumer-two bash
```

`sm` is mounted read-only at `/usr/local/bin/sm` in all four containers. Run `command -v sm` inside a shell to check it.

With the separate repo setup commands available, work through the roles in this order:

1. **repo**. Run `sm init repo demo` as root. Generate host keys with `ssh-keygen -A`, configure the `sm-publisher` and `sm-reader` SSH accounts as shown in the project README, and start `sshd`. The other containers reach the server at `repo`.
2. **admin**. Save the verified host key for `repo` in a known-hosts file. Run `sm init admin --prepare sm-publisher@repo demo ./verified-known-hosts` and transfer the displayed `publisher.pub` to the repo container. On **repo**, run `sm repo add-key demo publisher ./publisher.pub`. On **admin**, rerun initialization without `--prepare` to publish.
3. **consumer-one** and **consumer-two**. Run `sm init consumer` with a different consumer name in each container, such as `web-01` and `db-01`. Transfer the public bundles to **admin**, verify the fingerprints, and run `sm enroll` for each consumer.
4. **repo**. After each enrollment is published, run `sm repo add-key demo reader` with that bundle's `ssh.pub`. The consumer then has reader access and can clone as `sm-reader@repo` using its own SSH key.

Use the [project README](../../README.md#initialize-a-shared-store-and-enroll-a-host) for SSH configuration, fingerprint verification, and clone commands. If your checkout predates `sm init repo`, follow the store-admin setup documented in that checkout.

Use dummy credentials. Run `docker compose stop` to pause the lab and keep the container files, or `docker compose down` to remove the containers and their files.
