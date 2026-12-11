# Purpose

Secret-manager (`sm`) gives Docker Compose services the secrets they need at startup. It reads them from an encrypted password store, so project files can refer to entries by name. The store admin can share the encrypted store through Git, and each consumer can decrypt the entries assigned to it.
