# Project status

## Implemented

- Online ARM64 installers for Grafana 13.2.0, Prometheus 3.14.0, and the
  Grafana-signed Infinity 4.0.0 package.
- Official SHA-256 pinning before extraction.
- Loopback-only Grafana and Prometheus services with PID validation.
- Random Grafana admin password and persistent secret key.
- Prometheus 30-day plus 512 MB retention limits.
- Automatic Prometheus, Infinity, and dashboard provisioning.
- Configurable sing-box Bearer token without shell-evaluating the settings file.
- Free-space checks, log rotation, install locking, and HTTP health checks.
- Reproducible module ZIP build and configuration-generation tests.

## Verified locally

- POSIX shell parsing for every module script.
- Dashboard JSON transformation and datasource UID replacement.
- YAML generation and parsing, including a token containing quotes and spaces.
- ZIP integrity, required KernelSU entry points, and safe archive paths.
- Grafana, Prometheus, and Infinity hashes against official release metadata.

## Still requires a physical device

- KernelSU Manager installation and long-download behavior.
- Execution of the official ARM64 Grafana and Prometheus binaries under the
  device ROM and SELinux policy.
- Grafana loading the signed ARM64 Infinity backend.
- End-to-end scrape and dashboard rendering against the modified sing-box build.
- Measured RAM, battery, and steady-state storage use.

Do not mark the module production-ready until those device checks pass.
