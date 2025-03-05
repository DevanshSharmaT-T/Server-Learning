# Resources

## Official

- Documentation (latest v3): <https://doc.traefik.io/traefik/>
- Source and releases: <https://github.com/traefik/traefik>
- Release list (check for newer 3.x versions): <https://github.com/traefik/traefik/releases>
- Docker image: <https://hub.docker.com/_/traefik>
- v2 → v3 migration guide: <https://doc.traefik.io/traefik/migration/v2-to-v3/>
- Community forum: <https://community.traefik.io/>

## Topics to look up in the docs

The documentation is organised by topic and its page paths change between doc versions, so search from the documentation home rather than relying on deep links. The pages you will want most:

- Static vs dynamic configuration overview
- Docker provider: labels, `exposedByDefault`, port detection, socket security
- File provider
- Routers: rule matchers and priority
- Services: load balancing, sticky sessions, health checks, weighted services
- HTTP middlewares: every middleware, with label, YAML and TOML examples
- TLS: certificates, options, stores
- Let's Encrypt / ACME certificate resolvers
- API and dashboard
- Logs, access logs and metrics

## Related

- `traefik/whoami` (echo backend used in this repo): <https://github.com/traefik/whoami>
- Helm chart for Kubernetes: <https://github.com/traefik/traefik-helm-chart>
- Let's Encrypt documentation (rate limits, staging environment): <https://letsencrypt.org/docs/>
- Docker Compose documentation (see "interpolation" for why `$$`): <https://docs.docker.com/compose/>
- Mozilla SSL Configuration Generator (TLS settings, has a Traefik option): <https://ssl-config.mozilla.org/>
