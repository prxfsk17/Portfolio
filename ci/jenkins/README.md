# Jenkins (local lab)

Jenkins runs in Docker on your computer and builds this repository with the `Jenkinsfile` from the repository root.

Pipeline stages: **Lint** (ruff) -> **Test** (pytest, JUnit report) -> **Build image** -> **Smoke test image** (starts the image and calls `/health`) -> **Publish** (pushes to a local registry `localhost:5000`).

## Start

```bash
cd ci/jenkins
docker compose up -d --build
docker compose exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword
```

Open http://localhost:8081, paste the password, choose **Install suggested plugins**, create an admin user.

## Create the pipeline job

1. **New Item** -> name `portfolio` -> **Pipeline** -> OK.
2. Pipeline section: **Pipeline script from SCM** -> SCM **Git** -> Repository URL `https://github.com/prxfsk17/Portfolio.git` -> Branch `*/master` -> Script Path `Jenkinsfile` -> Save.
3. **Build Now**. After that Jenkins checks the repository every ~5 minutes (`pollSCM`) and builds new commits.

Check the result: open the build -> Console Output; the published image is visible with `curl http://localhost:5000/v2/portfolio/tags/list`.

## Design decisions

- The Docker socket of the host is mounted into the Jenkins container, so `docker build` runs on the host's Docker. It is simple, but whoever controls Jenkins controls Docker on the host. That is acceptable for a local lab and not for a shared server.
- Lint and tests run in a Python virtual environment inside the Jenkins container (not in a Docker agent), because a Docker agent would need the workspace path to exist on the host.
- The smoke test calls `/health` from inside the container with `docker exec`, so it does not depend on published ports.
- A local Jenkins cannot receive GitHub webhooks, so it polls the repository.

## Troubleshooting

- `docker: permission denied` -> the container must run as root (`user: root` in the compose file).
- Port already in use -> change the left number in `ports` (8081 is used because kind uses 8080).
- `ruff: command not found` -> `requirements-dev.txt` was not installed; check the Lint stage log.
- Push to `localhost:5000` fails -> check that the `registry` container is running (`docker compose ps`).
- Status: written and reviewed, but not yet run end to end; the first real run may need small fixes.
