FROM debian:bookworm-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash git gnupg openssh-client openssh-server pass passwd util-linux \
    && rm -rf /var/lib/apt/lists/* /etc/ssh/ssh_host_*

CMD ["sleep", "infinity"]
