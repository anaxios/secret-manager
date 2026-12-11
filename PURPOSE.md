# Purpose

Secret-manager gives workloads the secrets they need at startup. Project configuration identifies the secrets by entry name. An encrypted password store holds the values, which the workload receives at runtime. Docker Compose is the workload environment this project serves.

A store admin can publish a shared store through Git. The repo server distributes encrypted entries and their history. Each consumer can decrypt the entries addressed to its GPG key. This lets consumers share a way to receive updates while keeping decryption scoped to the entries they need.

## How to evaluate a change

- **Follow the secret value.** Identify where a secret is stored, when it becomes plaintext, and which service receives it. Keep project configuration focused on which entries the workload needs. Check whether a change creates another place where a secret value can be read or retained.
- **Identify the role and the permission.** The store admin uses a repository writer identity to publish updates. The consumer uses a repository reader identity to fetch them. A reader can retrieve the encrypted store and its history. The recipient policy determines who can decrypt each entry. Check which of these permissions a change needs or alters.
- **Define when an access change is complete.** Enrollment verifies a consumer's keys and publishes the recipient policy and any re-encrypted entries before granting repository reader access. For changes that span publishing and access grants, check what happens if one step succeeds and the next is interrupted. A retry should be able to finish without giving access to a different identity.
- **Account for copies and old credentials.** Revocation removes repository access and excludes the consumer from future encryption. A consumer may retain earlier ciphertext or plaintext. If an old credential must stop working, rotate it at the system that accepts it and distribute the replacement to the consumers that still need it.

Use [GLOSSARY.md](GLOSSARY.md) for the domain terms and [AGENTS.md](AGENTS.md) for contributor requirements and verification.
