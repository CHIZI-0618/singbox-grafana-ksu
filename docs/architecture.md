# Architecture and extension points

The module keeps all listeners on loopback and stores state below the root-only
/data/adb/singbox-observability directory. Installation pins and verifies
Grafana, Prometheus, and Infinity before activating new runtime directories.

Prometheus stores only low-cardinality time series. It does not persist
per-connection events. Infinity reads bounded live JSON from sing-box. This
keeps long-term trends external while sensitive connection details remain in
sing-box's in-memory ring.

The downloaded Infinity archive retains its Grafana-signed MANIFEST.txt.
The module verifies the archive SHA-256 before extraction and Grafana verifies
the plugin signature when loading it.

generate-config.sh creates root-only Prometheus and Grafana provisioning from
the persistent settings file. Stable datasource UIDs let the provisioned
dashboard work without an interactive import.

When updating upstream versions, change module/core.conf, verify hashes with
scripts/verify-upstream.sh, rebuild, and run the complete validation suite.
