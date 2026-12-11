# Glossary

Terms used in secret-manager's [usage guide](README.md), [implementation plan](PLAN.md), and [security notes](SECURITY.md). The definitions include the proposed separate repo-server setup and planned commands.

## Roles

A **role** describes a responsibility. A **host** is the machine or container where a role runs.

| Role | Definition |
| --- | --- |
| **Repo server** | Serves the bare repository over SSH. The **repo operator** configures the service and grants Git access. |
| **Store admin** | Holds the master GPG private key, manages recipients, enrolls consumers, and publishes the encrypted store. |
| **Consumer** | Enrolled identity with its own SSH and GPG keys. It fetches the store and decrypts its assigned entries. |

A **consumer name** identifies an enrollment, for example `web-01`. It selects the consumer directory at `hosts/<consumer-name>/`. The name can match the hostname. Existing examples use `HOST` for this command argument, and the enrollment bundle stores it in a file named `host`.

The **manual multi-host lab** uses four containers to exercise these three roles. `repo` runs the repo server, `admin` runs the store admin, and `consumer-one` and `consumer-two` run independent consumers.

## Store and encryption

| Term | Definition |
| --- | --- |
| **Password store**, **encrypted store** | The directory of GPG-encrypted entries that `pass` manages. The shared store tracks those entries in Git. |
| **Store entry**, **secret entry** | An encrypted `.gpg` file containing a secret and optionally notes. `sm` reads the first decrypted line as the secret value. |
| **Entry name** | Path relative to the store root, without the `.gpg` suffix. For example, `hosts/web-01/check` identifies `hosts/web-01/check.gpg`. |
| **`PASSWORD_STORE_DIR`** | Environment variable that selects the local password-store directory. The default is `~/.password-store`. |
| **`SM_STATE_DIR`** | Local directory for `sm` state and SSH identities. The default is `~/.local/state/secret-manager`. It is kept outside the admin password store. |
| **`SM_REPO_ROOT`** | Root directory for repositories and managed SSH authorization files in the separate repo-server setup. The default is `/srv/sm-stores`. |
| **Master GPG key** | The store admin's GPG identity. It is a recipient at the store root and in each consumer directory. |
| **GPG recipient** | Identity for which an entry is encrypted. A corresponding private key is needed to decrypt it. |
| **`.gpg-id`** | File that lists the recipients for a `pass` directory. The store root contains the master fingerprint. A consumer directory contains the master fingerprint and the consumer's GPG fingerprint. |
| **Consumer directory** | Directory assigned to one consumer, for example `hosts/web-01/`. |
| **Re-encryption** | Encrypting an entry again for a changed recipient list. It updates current ciphertext and preserves the secret value. |
| **Ciphertext** | Encrypted form of a secret. Consumers can fetch shared ciphertext and Git history. GPG recipients determine which values each consumer can decrypt. |
| **Plaintext** | Decrypted secret value. It is present in memory while `sm` loads it and in the environment used by Compose. |
| **Credential rotation** | Replacing the underlying credential and publishing the replacement. Rotation is needed after exposure because a consumer may retain old ciphertext or plaintext. |

## Identity and access

**Publisher** and **reader** are Git access roles. The store admin uses publisher access. Consumers use reader access.

| Term | Definition |
| --- | --- |
| **Publisher** | Can push updates using its authorized publisher key. The separate workflow uses the `sm-publisher` account. |
| **Reader** | Can fetch the store. This access is also called **fetch-only** or **pull-only**. The separate workflow uses the `sm-reader` account. |
| **SSH identity** | Key pair used to authenticate to the repo server. The publisher and each consumer have distinct identities. Managed identities use ECDSA P-384. |
| **SSH host key** | Key that identifies the server to connecting SSH clients. Clients verify it against a trusted entry in `known_hosts`. |
| **`known_hosts`** | Client-side list of trusted SSH server public keys. The store admin and consumers use it to verify the repo server. |
| **Fingerprint** | Digest used to verify a public key. Enrollment checks both the consumer's SSH fingerprint and full GPG fingerprint against values verified independently of its bundle. |
| **Publisher public key**, **`publisher.pub`** | Public half of the store admin's Git publishing identity. The repo operator uses it to authorize pushes in the separate repo-host workflow. |
| **Public enrollment bundle** | Directory exported by `sm init consumer` containing `host`, the SSH public key `ssh.pub`, and the GPG public key `gpg.asc`. |
| **Enrollment record**, **`.sm-enrollment`** | File tracked under the consumer directory that records the consumer's verified SSH and GPG fingerprints. The separate workflow checks the published record before authorizing a reader key. |
| **SSH access grant** | Server-side authorization for a public key to use a designated Git repository. Publisher grants allow Git receive. Reader grants allow Git upload. |
| **`authorized_keys`** | Server-side list of allowed SSH public keys and any restrictions attached to them. It controls which keys may log in and what those sessions may do. |
| **Forced command** | SSH restriction that runs a specified Git server command for a key. A publisher key runs `receive-pack`; a reader key runs `upload-pack`. |
| **Revocation** | Removing a consumer's SSH authorization and excluding its GPG key from future encryption. Credentials the consumer could access may also need rotation. |

## Git and enrollment

| Term | Definition |
| --- | --- |
| **Bare repository** | Git repository without a working checkout. The repo server uses it to serve the shared store. |
| **Checkout** | Local working copy of the store, including the encrypted entry files. |
| **Publish**, **push** | Send local Git commits to the shared bare repository. The initialization and enrollment flow publishes to `main`. |
| **Fetch**, **pull** | Fetch downloads Git data. Pull fetches and updates the local checkout. A fast-forward pull updates the branch only when the existing history can be extended directly. |
| **Enrollment** | Verify the consumer's public bundle and fingerprints, set its directory's GPG recipients, re-encrypt existing entries, and publish the result. In the separate workflow, the repo operator grants reader access afterward. |
| **Pending enrollment** | Enrollment commit kept locally when publication fails so the store admin can retry with the same verified keys. |
| **Repo initialization** | Set up the bare repository and its publisher and reader accounts on the repo server. The separate workflow uses `sm init repo REPO`. |
| **Store admin initialization** | Prepare the local store, master recipient, and publisher identity. In the separate workflow, `sm init admin --prepare` exports the public key before access is granted. Rerunning without `--prepare` publishes the initial commit. |
| **Consumer initialization** | Generate or reuse the consumer's own SSH and GPG identities and export its public bundle with `sm init consumer CONSUMER BUNDLE_DIR`. |
| **`sm enroll CONSUMER`** | Command the store admin uses to publish an enrollment. |
| **`sm repo add-key`** | Repo-side command in the separate workflow that grants publisher or reader SSH access from a public key file. |
| **`sm sync`** | Planned consumer command to fetch updates into its local store. |
| **`sm revoke CONSUMER`** | Planned command to revoke a consumer's access. |

## Compose integration

| Term | Definition |
| --- | --- |
| **`sm`** | The secret-manager command. With no matching subcommand, it loads project secrets and runs `docker compose up`. |
| **Compose project** | Workload defined by a Compose file and its services. Run `sm` from the project directory so Compose discovers the project and `sm` finds `.secrets`. |
| **`.secrets` mapping** | Project file containing `NAME=ENTRY` lines that map environment variable names to password-store entry names. The file holds entry names. |
| **Environment injection** | Supplying decrypted values as environment variables to the Compose process. A service's Compose configuration determines which values its container receives. |
| **Compose secret** | A Compose mechanism that can expose a secret to a service as a file under `/run/secrets/` when the service supports reading one. |
| **Reserved variable name** | Name that `sm` rejects as a mapping target because it controls the shell, loader, Docker, Compose, or the wrapper itself. Examples include `PATH`, `DOCKER_HOST`, and names beginning with `cws_`. |
| **Compose argument forwarding** | Passing workload arguments such as flags and service names to `docker compose up`. A leading `--` lets a service name match an `sm` subcommand name. |
