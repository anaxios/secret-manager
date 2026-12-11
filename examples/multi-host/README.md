# Manual multi-host lab

From this directory, start the four containers. Each installs its packages on startup.

```sh
docker compose up -d
docker compose logs -f
```

Once package installation finishes, press Ctrl+C to leave the log view. Open a shell in whichever host you want to work on.

```sh
docker compose exec repo bash
docker compose exec admin bash
docker compose exec consumer-one bash
docker compose exec consumer-two bash
```

`sm` is mounted read-only at `/usr/local/bin/sm` in all four containers. Run `command -v sm` inside a shell to check it.

- **repo** is the Git server. Set up the SSH account and start `sshd` here. Other containers reach it at the hostname `repo`.
- **admin** holds the master GPG key. Use `sm init admin` here, then run `sm enroll` for each consumer.
- **consumer-one** and **consumer-two** each run `sm init consumer` to create their own identities. Transfer each public bundle to the admin and try fetching with the enrolled key.

See the [project README](../../README.md#initialize-a-shared-store-and-enroll-a-host) for command arguments and fingerprint verification. Use dummy credentials. Run `docker compose stop` to pause the lab and keep the container files, or `docker compose down` to remove the containers and their files.
