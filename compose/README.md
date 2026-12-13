# Container Definitions

Do not add production Compose files until the Phase 3 and Phase 5 prerequisites
are documented and approved.

Future Compose files must:

- Pin image tags.
- Avoid privileged mode.
- Avoid Docker socket mounts.
- Bind sensitive ports privately.
- Use explicit volumes under `/srv/containers`.
- Add health checks, resource limits, and restart policies.
- Never include populated secrets.
