# Resources

## Official

- Website, releases, and support status of each branch: <https://www.haproxy.org/>
- Documentation for every version (configuration manual, management guide): <https://docs.haproxy.org/>
- Docker image: <https://hub.docker.com/_/haproxy>
- Source: <https://github.com/haproxy/haproxy>
- Debian / Ubuntu packages for current branches: <https://haproxy.debian.net/>

The two documents you will use most, both on docs.haproxy.org under your version:

- **Configuration Manual**: every keyword, sample fetch, converter and ACL, with the sections it is valid in.
- **Management Guide**: command line options, signals, reloads, the Runtime API (stats socket) commands, and the stats CSV columns.

## Deep dives

- HAProxy Technologies blog (official, many in-depth articles on ACLs, logging, health checks, the stats page, rate limiting): <https://www.haproxy.com/blog/>
- HAProxy Technologies documentation and tutorials: <https://www.haproxy.com/documentation/>

## Tools

- Mozilla SSL Configuration Generator (has an HAProxy option): <https://ssl-config.mozilla.org/>
- SSL Labs server test (public sites): <https://www.ssllabs.com/ssltest/>
- Certbot: <https://certbot.eff.org/>
- `traefik/whoami` (echo backend used in this repo): <https://github.com/traefik/whoami>
