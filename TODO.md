# Development status

Implemented in the current working tree:
- Direct v1 API discovery; no rinat runtime dependency.
- Observation quotas per requested taxon, first eligible photo/all photo modes.
- Cursor pagination and top-up after photo exclusions or failures.
- AWS default, explicit static source; individual license checks.
- Project/user/place/date filters and additional named API filters.
- Per-photo metadata/checksums and incremental CSV reporting.
- Offline regression fixtures covering quota, license, multi-photo and file behavior.

Next priorities:
- Live API/AWS integration smoke tests in an environment with network access.
- HTTP retries/backoff and image decoding/integrity validation.
- Persisted manifest-based resume and run history.
- AWS metadata snapshot acquisition and indexed queries for bulk use.
- Taxon/project/user URL resolution and unambiguous taxon name matching.
- Sampling strategies and reproducible random/stratified selections.
- CI and release preparation.
- Optional validated natural-language query adapter after API stabilization.

Overwrite replaces matching files; never reset an entire destination implicitly.
