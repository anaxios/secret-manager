FROM debian:bookworm-slim AS git-base
RUN apt-get update \
    && apt-get install -y --no-install-recommends bash ca-certificates git util-linux \
    && rm -rf /var/lib/apt/lists/*
COPY container.sh /usr/local/bin/lab-container
ENTRYPOINT ["/bin/bash", "/usr/local/bin/lab-container"]

FROM git-base AS repo
RUN apt-get update \
    && apt-get install -y --no-install-recommends openssh-server passwd \
    && rm -rf /var/lib/apt/lists/* /etc/ssh/ssh_host_* \
    && useradd --create-home --shell /bin/bash git \
    && passwd -d git
COPY sshd_config /etc/ssh/lab_sshd_config
CMD ["repo"]

FROM git-base AS client
RUN apt-get update \
    && apt-get install -y --no-install-recommends gnupg openssh-client pass \
    && rm -rf /var/lib/apt/lists/*
