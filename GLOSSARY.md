# Glossary

## Roles

### Role

A set of responsibilities in the secret-sharing workflow. One person or system can fill more than one role.

### Host

A machine or runtime environment where a role operates. A host can support multiple roles, and a role can operate across multiple hosts.

### Repo server

The service that stores and distributes the shared repository. It serves encrypted entries without needing the keys to decrypt them.

### Repo operator

The person responsible for operating the repo server and managing access to its repositories.

### Store admin

The person responsible for the contents of a password store, the choice of encryption recipients, and the publication of store updates.

### Secret consumer, consumer

An identity representing a workload or host that needs secrets from a shared store. A consumer fetches store updates using a repository reader identity and decrypts entries addressed to its GPG key.

### Consumer name

A label used to identify a consumer within a store and associate it with its enrollment record and assigned entries.

## Store and encryption

### Secret

A value that must be kept confidential, such as a password or API token.

### Credential

A secret used to authenticate to a system or gain access to a resource.

### Password store

A collection of encrypted secret entries organized by name.

### Shared store

A password store whose encrypted entries and history are distributed through a shared repository.

### Store entry

A named record containing a secret value and any accompanying notes. The record is encrypted at rest.

### Entry name

A path within the store that identifies an entry.

### Consumer directory

A part of the store reserved for entries assigned to one consumer. Its recipient policy also allows the store admin to decrypt those entries.

### Recipient policy

The set of GPG keys designated to receive entries in a store or directory. Changing the policy affects existing entries once they are re-encrypted.

### GPG recipient

A key designated during encryption so that the holder of the corresponding private key can decrypt the resulting ciphertext.

### Master GPG key

The store-wide GPG identity controlled by the store admin. It is included in recipient policies so the store admin can decrypt entries throughout the store.

### Ciphertext

The encrypted form of an entry. A repository reader can retrieve ciphertext for the whole shared store, while the recipients of each encrypted entry determine who can decrypt it.

### Plaintext

The readable contents of an entry before encryption or after decryption, including its secret value and any notes.

### Re-encryption

Encrypting the same contents again, typically for a different set of recipients. Copies of the earlier ciphertext remain decryptable with the keys originally designated for them.

### Credential rotation

Replacing a credential at the system that accepts it, invalidating the old value, and distributing the new value to the consumers that still need it.

## Identity and access

### Repository writer

An SSH identity authorized to push commits to a designated repository. The store admin uses this identity to publish store updates.

### Repository reader

An SSH identity with fetch-only access to the encrypted store and its history in a designated repository.

### SSH identity

A key pair that identifies a client to the repo server. The repo server uses the public key to look up which operations the client may perform.

### SSH host key

A key that identifies the repo server to an SSH client. The client verifies it against a trusted public key for that server.

### Fingerprint

A digest that identifies a public key. During enrollment the store admin compares the fingerprints of the supplied keys with fingerprints obtained through an independently trusted channel.

### Provisioning access

Administrative access to the repo server used to set up repositories and manage SSH access grants.

### SSH access grant

Permission for a specific SSH identity to perform a Git operation, such as fetching or pushing, on a designated repository.

### Forced command

A server-side SSH restriction that binds a key to a specific command. It can limit a repository reader to fetching from one repository.

### Revocation

Removing a consumer's repository access and excluding it from future encryption. The consumer may retain copies of ciphertext and plaintext it already obtained. Credential rotation invalidates the old credential values.

## Git and enrollment

### Bare repository

A Git repository that stores commits and branches without a working copy of the files.

### Checkout

A local working copy of the store at a selected Git revision.

### Publish

Make store updates available to repository readers by pushing their commits to the shared repository.

### Fetch

Retrieve commits and other Git data from the shared repository. Fetching by itself leaves the working copy at its current revision.

### Sync

Update a local store checkout with published changes.

### Fast-forward update

Move a branch to a descendant commit while preserving all commits already on that branch.

### Public enrollment bundle

A package containing a consumer name and the SSH and GPG public keys presented for that consumer.

### Enrollment record

A store record associating a consumer name with its verified SSH and GPG fingerprints.

### Enrollment

Establish a consumer's access to a shared store. The store admin verifies the consumer's keys, records the association, and publishes the recipient policy and any re-encrypted entries before repository reader access is granted.

### Pending enrollment

An enrollment whose keys have been verified but whose publication or repository reader access grant is still outstanding.

## Compose integration

### Compose project

A workload whose services and their configuration are defined together in Docker Compose.

### Secret mapping

An association between an environment variable name and a store entry name. It identifies which secret value supplies that variable at runtime.

### Environment injection

Passing resolved secret values to Compose as environment variables. The project configuration determines which values reach each service.

### Compose secret

A secret that a Compose project makes available to an authorized service as a file.
