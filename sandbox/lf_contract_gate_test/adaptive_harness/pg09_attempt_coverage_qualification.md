# PG09 attempt coverage

The existing summary accepts the two historical sources and the two current recorder sources. It reports edge time, context reads, context bytes and elapsed time since the previous attempt separately. Unknown values retain a null sum when no observations exist. The summary keeps native usage unattested and never writes to either ledger. Elapsed wall time is not a worker or judge duration.

The fixture covers valid zero, missing measurements, fractional overhead, duplicate identity, unknown source and invalid numeric fields. No synthetic traffic or new measurement writer is introduced.
