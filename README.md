# secret-manager

Secret-manager supplies secrets to Docker Compose services at startup. Your project configuration names the entries it needs. An encrypted password store holds the values, and `sm` supplies them when the service starts.

The commands below describe the proposed CLI. Start with a local store for one host, or set up a shared store when consumers need to receive updates from a store admin.

## Check your setup

Run `sm doctor` on the host where you plan to set up a store or run a workload. It checks for `pass` and GnuPG where secrets are stored or decrypted, Git and SSH for shared-store access, and Docker Compose where workloads run. It reports missing tools and configuration that needs attention for the workflow you plan to use.

```sh
sm doctor
```

## Start a project with a local store

Have `sm` available on the host where you run Docker Compose. From the Compose project directory, initialize a store, save a secret, and map it to the environment variable your service expects.

```sh
sm store init
sm secret set app/database-password
sm project map DATABASE_PASSWORD app/database-password
sm up
```

Enter the secret value at the prompt. The mapping records the entry name. Configure the Compose service to receive `DATABASE_PASSWORD` from the startup environment.

When the value changes, update the same entry with `sm secret set` and start the project with `sm up` so the service receives the new value.

## Share a store

A shared store uses a repo server to distribute encrypted entries. The store admin publishes updates using a repository writer identity. Each consumer fetches them using a repository reader identity and decrypts its assigned entries.

1. **Set up the store.** Ask the repo operator for a repository location, provisioning access, and a trusted copy of the server host key. As the store admin, verify the server identity when prompted.

   ```sh
   sm store init --repo ssh://git.example.org/team-store
   ```

2. **Prepare the consumer.** On the host that runs the workload, verify the same server identity, choose a consumer name, and create a public enrollment bundle.

   ```sh
   sm consumer prepare web --repo ssh://git.example.org/team-store --bundle ./web-enrollment
   ```

   Send the public bundle to the store admin. Confirm the consumer's SSH and GPG fingerprints through a trusted channel independent of the bundle.

3. **Enroll the consumer and publish its first entry.** As the store admin, enter the independently confirmed fingerprints when prompted. Enrollment publishes the recipient policy and any re-encrypted entries before granting reader access.

   ```sh
   sm consumer enroll ./web-enrollment
   sm secret set app/database-password --consumer web
   sm publish
   ```

4. **Start the workload.** On the consumer host, sync the store. From the Compose project directory, configure the mapping once and start the project.

   ```sh
   sm sync
   sm project map DATABASE_PASSWORD app/database-password
   sm up
   ```

For later updates, the store admin saves the new value and runs `sm publish`. The consumer runs `sm sync` and starts the project with `sm up` to use the updated value.

## Remove a consumer

As the store admin, run `sm consumer revoke web` to remove the consumer's repository access and exclude it from future encryption. A consumer may retain earlier copies of entries or secret values. To invalidate an old credential, rotate it at the system that accepts it and publish the replacement for the consumers that still need it.

## Project information

See [PURPOSE.md](PURPOSE.md) for the project's goals, [GLOSSARY.md](GLOSSARY.md) for its terminology, and [AGENTS.md](AGENTS.md) for contributor guidance.

## Versioning

Secret-manager uses Semantic Versioning for its public interface. Supported commands, options, and project configuration are part of that interface. Use a major release for incompatible changes, a minor release for backward-compatible additions or deprecations, and a patch release for compatible fixes. Document deprecations and breaking changes, and publish each release with a new version and tag.
