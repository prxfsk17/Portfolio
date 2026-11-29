FROM jenkins/jenkins:lts-jdk17

USER root

# Python (for lint and tests) and the Docker CLI (it talks to the host's Docker through the mounted socket)
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl gnupg python3 python3-venv python3-pip \
    && install -m 0755 -d /etc/apt/keyrings \
    && curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc \
    && chmod a+r /etc/apt/keyrings/docker.asc \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $(. /etc/os-release && echo "$VERSION_CODENAME") stable" > /etc/apt/sources.list.d/docker.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends docker-ce-cli \
    && rm -rf /var/lib/apt/lists/*

# Plugins used by the Jenkinsfile (git, pipeline, timestamps, JUnit)
RUN jenkins-plugin-cli --plugins git workflow-aggregator timestamper junit

# The container runs as root so that it can use the mounted Docker socket (acceptable for a local lab only).
