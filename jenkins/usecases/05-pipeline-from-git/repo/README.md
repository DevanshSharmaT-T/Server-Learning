# app

The application repository for usecase 05. `seed` pushes this folder to
`git://git-server/app.git` on every `docker compose up -d`.

- `Jenkinsfile`: the pipeline Jenkins runs
- `build.sh`, `test.sh`: called by the pipeline
- `src/hello.sh`: the "application"
