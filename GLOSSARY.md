# Glossary

Terms used in secret-manager's [usage guide](README.md), [implementation plan](PLAN.md), and [security notes](SECURITY.md). The definitions include the proposed separate repo-host workflow and planned commands.

## Hosts and roles

| Term | Definition |
| --- | --- |
| **Admin host** | Machine that holds the master GPG private key, verifies consumer identities, manages recipients, and publishes the encrypted store. |
| **Consumer host** | Machine that fetches the shared store and decrypts entries assigned to its GPG key. Each consumer has its own SSH and GPG identities. |
| **Git server**, **repo host** | Machine that houses the bare Git repository and serves it over SSH. Publishing and fetching happen here. |
| **Repo operator** | Person who sets up the Git server and grants SSH access. In the separate repo-host workflow, the operator runs `sm init repo` and `sm repo add-key` locally. |
| **Publisher** | Git role that pushes encrypted store updates. In the separate workflow, the admin's publisher key authenticates as the dedicated `sm-publisher` account. |
| **Reader**, **fetch-only**, **pull-only** | Git role that can retrieve repository data but cannot push. In the separate workflow, each consumer has its own key for the dedicated `sm-reader` account. |
| **Manual multi-host lab** | Four Compose services for trying the workflow by hand. `repo` and `admin` represent the Git server and admin host. `consumer-one` and `consumer-two` represent two independent readers. |

## Store and encryption

| Term | Definition |
| --- | --- |
| **Password store**, **encrypted store** | The directory of GPG-encrypted entries that `pass` manages. The shared store tracks those entries in Git. |
| **Store entry**, **secret entry** | An encrypted `.gpg` file containing a secret and optionally notes. `sm` reads the first decrypted line as the secret value. |
| **Entry name** | Path relative to the store root, without the `.gpg` suffix. For example, `hosts/web-01/check` identifies `hosts/web-01/check.gpg`. |
| **`PASSWORD_STORE_DIR`** | Environment variable that selects the local password-store directory. The default is `~/.password-store`. |
| **`SM_STATE_DIR`** | Local directory for `sm` state and SSH identities. The default is `~/.local/state/secret-manager`. It is kept outside the admin password store. |
| **`SM_REPO_ROOT`** | Root directory for repositories and managed SSH authorization files in the separate repo-host workflow. The default is `/srv/sm-stores`. |
| **Master GPG key** | Admin's GPG identity. Its public key is a recipient for the shared store and each managed host directory. Its private key lets the admin decrypt their entries. |
| **GPG recipient** | Identity for which an entry is encrypted. A corresponding private key is needed to decrypt it. |
| **`.gpg-id`** | File that lists the recipients for a `pass` directory. The store root contains the master fingerprint. A managed host directory contains the master fingerprint and the host's GPG fingerprint. |
| **Host directory** | Directory under `hosts/HOST/` assigned to one enrolled consumer, for example `hosts/web-01/`. |
| **Re-encryption** | Encrypting an entry again for a changed recipient list. It updates current ciphertext and preserves the secret value. |
| **Ciphertext** | Encrypted form of a secret. Consumers can fetch shared ciphertext and Git history. GPG recipients determine which values each consumer can decrypt. |
| **Plaintext** | Decrypted secret value. It is present in memory while `sm` loads it and in the environment used by Compose. |
| **Credential rotation** | Replacing the underlying credential and publishing the replacement. Rotation is needed after exposure because a host can retain old ciphertext or plaintext. |

## Identity and access

| Term | Definition |
| --- | --- |
| **SSH identity** | Key pair used to authenticate to the Git server. The publisher and each consumer have distinct identities. Managed identities use ECDSA P-384. |
| **SSH host key** | Key that identifies the server to connecting SSH clients. Clients verify it against a trusted entry in `known_hosts`. |
| **`known_hosts`** | Client-side list of trusted SSH server public keys. The admin and consumers use it to verify the repo host. |
| **Fingerprint** | Digest used to verify a public key. Enrollment checks both the consumer's SSH fingerprint and full GPG fingerprint against values verified independently of its bundle. |
| **Publisher public key**, **`publisher.pub`** | Public half of the admin's Git publishing identity. The repo operator uses it to authorize pushes in the separate repo-host workflow. |
| **Public enrollment bundle** | Directory exported by `sm init consumer` containing `host`, the SSH public key `ssh.pub`, and the GPG public key `gpg.asc`. |
| **Enrollment record**, **`.sm-enrollment`** | File tracked under the host directory that records the consumer's verified SSH and GPG fingerprints. The separate repo-host workflow checks the published record before authorizing a reader key. |
| **SSH access grant** | Server-side authorization for a public key to use a designated Git repository. Publisher grants allow Git receive. Reader grants allow Git upload. |
| **`authorized_keys`** | Server-side list of allowed SSH public keys and any restrictions attached to them. It controls which keys may log in and what those sessions may do. |
| **Forced command** | SSH restriction that runs a specified Git server command for a key. A publisher key runs `receive-pack`; a reader key runs `upload-pack`. |
| **Revocation** | Removing a host's SSH authorization and excluding its GPG key from future encryption. Credentials the host could already access may also need rotation. |

## Git and host workflow

| Term | Definition |
| --- | --- |
| **Bare repository** | Git repository without a working checkout. The repo host stores and serves the shared store's Git data here. |
| **Checkout** | Local working copy of the store, including the encrypted entry files. |
| **Publish**, **push** | Send local Git commits to the shared bare repository. The initialization and enrollment flow publishes to `main`. |
| **Fetch**, **pull** | Fetch downloads Git data. Pull fetches and updates the local checkout. A fast-forward pull updates the branch only when the existing history can be extended directly. |
| **Enrollment** | Verify the host's public bundle and fingerprints, set its GPG recipients, re-encrypt existing entries in its directory, and publish the result. In the separate workflow, the repo operator grants reader access afterward. |
| **Pending enrollment** | Enrollment commit kept locally when publication fails so the admin can retry with the same verified keys. |
| **Repo initialization** | Set up the bare repository and its publisher and reader accounts on the repo host. The separate workflow uses `sm init repo REPO`. |
| **Admin initialization** | Prepare the local store, master recipient, and publisher identity. In the separate workflow, `sm init admin --prepare` exports the public key before access is granted. Rerunning without `--prepare` publishes the initial commit. |
| **Consumer initialization** | Generate or reuse the consumer's own SSH and GPG identities and export its public bundle with `sm init consumer HOST BUNDLE_DIR`. |
| **`sm enroll HOST`** | Admin-side command that verifies the bundle, updates the host's recipients, and publishes the enrollment. |
| **`sm repo add-key`** | Repo-side command in the separate workflow that grants publisher or reader SSH access from a public key file. |
| **`sm sync`** | Planned consumer command to fetch updates into its local store. |
| **`sm revoke HOST`** | Planned command to remove the host's Git access and exclude its GPG key from future encryption. |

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
