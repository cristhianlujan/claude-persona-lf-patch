# PG09 attempt coverage

The existing summary accepts the two historical sources and the two current recorder sources. It reports edge time, context reads, context bytes and elapsed time since the previous attempt separately. Unknown values retain a null sum when no observations exist. The summary keeps native usage unattested and never writes to either ledger. Elapsed wall time is not a worker or judge duration.

The fixture covers valid zero, missing measurements, fractional overhead, duplicate identity, unknown source and invalid numeric fields. No synthetic traffic or new measurement writer is introduced.

The committed summary source is `scripts/lf_profile_native_resume.py` with SHA-256 `746f7fbae43fd0f5110568e26cbeffc03df03665906b1e3f7e63644b6a10ddb7`. The native receiver materializes its existing transport patch before admission. This qualification pins the unchanged test, this source digest and the patch separately. The committed Python source is compared with the exact Git blob and the unit test evaluates its summary. No workflow or transport changes.
