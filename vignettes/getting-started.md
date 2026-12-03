Using inatimgR: functions, filters, downloads, and logs
================

Functions, filters, photo selection, and download reports. Examples make
live requests when run; they are not executed when the guide is built.

When working from the repository, use `devtools::load_all(".")` to load
the current code, or reinstall the local package before using
`library(inatimgR)`. An already installed older version will not have
the new functions/arguments.

## The main functions

| Function | Purpose | Downloads images? |
|----|----|----|
| `download_inat_photos()` | Query the API, select eligible photos, download files, and save logs | Yes by default; `download = FALSE` previews |
| `find_inat_photos()` | Convenient metadata-only version of the main workflow | No |
| `filter_photos()` | Filter an existing `data.table` by license, photo IDs, and row limit | No; no network requests |
| `download_photos()` | Download an existing table of photo IDs/extensions | Yes; no observation discovery or quota filling |
| `attribution()` | Build attribution text from names, logins, and license codes | No |
| `opendata_photo_url()` | Construct AWS image URLs | No; it does not check availability |
| `photo_id_from_url()` | Extract photo IDs from image URLs | No |
| `extension_from_url()` | Extract image extensions | No |

The normal entry points are `download_inat_photos()` and
`find_inat_photos()`. The smaller functions support custom workflows.

## Observation quotas and photos

`maxresults = 1000` means 1,000 qualifying **observations per requested
taxon**. It does not mean 1,000 initial API rows followed by filtering.

The downloader requests more batches after exclusions and failed
observations. It stops when the target is reached, the search is
exhausted, or `max_requests` is reached. API errors propagate and leave
an incomplete checkpoint when possible. Filters are never relaxed to
reach the quota.

- `photos = "first"` (default): first eligible photo in API order,
  normally the main photo. If it fails, the next eligible photo is
  tried. One successful image (or matching existing nonempty file)
  qualifies the observation.
- `photos = "all"`: attempt every individually eligible photo from those
  observations. Some additional photos may fail even though their
  observation counts as successful. Each photo has its own metadata and
  result row.

This is ascending-ID selection, not a random or statistically
representative sample. Observation quality/date/taxon apply to the
observation; licenses, dimensions, photo order, and image-file
properties apply to each image.

## Arguments: `download_inat_photos()`

All of these also work in `find_inat_photos()`, except `download`.

| Argument | Default | Meaning |
|----|----|----|
| `taxon_name` | `NULL` | One name or a vector of names; each gets its own quota |
| `taxon_id` | `NULL` | API taxon ID(s); a combined ID filter is one query group, not separate per-ID quotas |
| `query` | `NULL` | API text search, not a substitute for an exact taxon identifier |
| `project_id` | `NULL` | Project ID or API-supported slug |
| `user_id` | `NULL` | Observer ID or API-supported login |
| `place_id` | `NULL` | iNaturalist place ID(s) |
| `date_from`, `date_to` | `NULL` | Inclusive observation dates, `YYYY-MM-DD`; not query dates |
| `year`, `month`, `day` | `NULL` | Optional observation date components |
| `bounds` | `NULL` | `c(south_latitude, west_longitude, north_latitude, east_longitude)` |
| `geo` | `TRUE` | Require coordinates; FALSE omits this requirement |
| `annotation` | `NULL` | `c(term_id, value_id)` |
| `quality` | `"research"` | `research`, `needs_id`, `casual`, or `all`; observation quality, not photo sharpness |
| `photo_license` | `"open"` | A license code/vector or a preset described below |
| `maxresults` | `100` | Target qualifying observations per requested name/query group |
| `photos` | `"first"` | `first` or `all` eligible photos per observation |
| `source` | `"opendata"` | AWS Open Data; use `static` only explicitly |
| `size` | `"large"` | `square`, `thumb`, `small`, `medium`, `large`, `original` |
| `dest_dir` | `"downloads"` | Image destination; multiple requested names get subfolders |
| `download` | `TRUE` | FALSE plans candidates without checking remote image availability |
| `overwrite` | `FALSE` | TRUE replaces matching files; never clears the destination |
| `write_csv` | `TRUE` | Save the photo manifest and run log |
| `csv_path` | `NULL` | Defaults to `<dest_dir>/inat_download_manifest.csv` |
| `run_log_path` | `NULL` | Defaults to the manifest filename stem plus `_run_log.csv` |
| `timeout` | `60` | Per-HTTP-request timeout in seconds |
| `connect_timeout` | `10` | Connection timeout in seconds |
| `sleep_s` | `1` | Minimum gap between discovery requests; must be at least one second |
| `max_requests` | `1000` | Discovery request cap per requested taxon/query group |
| `verbose` | `FALSE` | Print download URLs |
| `...` | — | Additional named API filters; reserved controls cannot be overridden |

With multiple filters, records must satisfy the combined request.
URL/name resolution for projects/users and advanced multi-project
behavior are not abstracted by the package. Values must be accepted by
the iNaturalist API.

### Licenses and image sizes

Explicit licenses: `cc0`, `cc-by`, `cc-by-sa`, `cc-by-nc`, `cc-by-nd`,
`cc-by-nc-sa`, `cc-by-nc-nd`.

| Preset | Meaning |
|----|----|
| `open` | All seven CC/CC0 codes above, including licenses with restrictions |
| `wikicommons` | CC0, CC-BY, CC-BY-SA |
| `all` | No license restriction; AWS still only considers recognized CC/CC0 photos |
| `rights_reserved` | Photos with no reported reuse license; requires static source |

Legacy names remain accepted, but prefer the clearer names above.
Unknown permission stays unknown. Missing photo licenses never inherit
the observation license. The low-level `download_photos()` does **not**
apply license policy; filter and inspect its input yourself.

Downloading does not grant additional rights. Follow each photo’s
license. Obtain rights-holder permission for all-rights-reserved images
or uses outside the applicable license. AWS availability does not mean
unrestricted reuse.

Image sizes describe versions, not sharpness. AWS documents approximate
maximum dimensions of 240px (`small`), 500px (`medium`), 1024px
(`large`), and 2048px (`original`). The recorded original dimensions
from the API are not measured dimensions of the resized downloaded file.

## Examples

### 1. Metadata/candidates only

``` r
library(inatimgR)
candidates <- find_inat_photos(
  taxon_name = "Ipomoea purpurea",
  maxresults = 20,
  photo_license = c("cc0", "cc-by", "cc-by-sa"),
  dest_dir = "downloads/candidates"
)
View(candidates)
attr(candidates, "run_summary")
```

This still queries the API and, by default, writes CSVs. It does not
download images. Rows include selected (`planned`), excluded, and
unselected photos. Use `write_csv = FALSE` to return only an in-memory
table.

### 2. Default main/first eligible image

``` r
report <- download_inat_photos(
  taxon_name = "Ipomoea purpurea", maxresults = 1000,
  dest_dir = "downloads/purpurea"
)
```

### 3. All eligible images from 1,000 observations per species

``` r
report <- download_inat_photos(
  taxon_name = c("Ipomoea purpurea", "Ipomoea indica"),
  maxresults = 1000, photos = "all", size = "medium",
  photo_license = "wikicommons", dest_dir = "downloads/two_species"
)
```

### 4. Date/place/project/observer filters

``` r
# Replace identifiers with real values. Keep only the filters you need.
report <- find_inat_photos(
  project_id = "YOUR_PROJECT_SLUG", user_id = "YOUR_USERNAME",
  date_from = "2020-01-01", date_to = "2025-12-31",
  quality = "research", maxresults = 20,
  dest_dir = "downloads/project_preview"
)
# A geographic alternative:
regional <- find_inat_photos(
  taxon_name = "Ipomoea purpurea", maxresults = 20,
  bounds = c(18, -99, 20, -97), write_csv = FALSE
)
```

### 5. Filter saved candidates, then download their images

``` r
selected <- candidates[status == "planned"]
selected <- filter_photos(selected, licenses = c("cc0", "cc-by"))
files <- download_photos(
  selected, dest_dir = "downloads/from_candidates", size = "large"
)
# Join individual metadata back to the low-level download results.
photo_log <- merge(files, as.data.frame(selected), by = "photo_id", all.x = TRUE)
data.table::fwrite(photo_log, "downloads/from_candidates/photo_log.csv")
```

The low-level downloader expects a `data.table` with `photo_id` and
`extension`; optional `file_stem` controls naming. Its other arguments
are `dest_dir`, `size`, `source`, `overwrite`, `timeout`,
`connect_timeout`, and `verbose`. It returns download results; it does
not automatically retain the entire candidate table or write a report.
`filter_photos()` also accepts `photo_ids` and `limit` (photo rows, not
observation quotas).

When merging, photo IDs must be unique in the selected table; for
overlapping queries, preserve observation/request keys rather than
multiplying join rows.

### 6. Existing files and overwrite

``` r
# Rerun the same query/destination: existing matching nonempty files are skipped.
report <- download_inat_photos(
  taxon_name = "Ipomoea purpurea", maxresults = 100,
  dest_dir = "downloads/purpurea", overwrite = FALSE
)
# Explicitly replace matching files:
# report <- download_inat_photos(..., overwrite = TRUE)
```

This is **file-based skipping, not previous-log resume**. It only
recognizes expected paths for the current selection/size. It does not
recognize moved files, track previously downloaded IDs in another
destination, or skip all earlier observations to collect 100 *new* ones.
Existing files count toward the target. Changing size can legitimately
create a new image file for the same photo ID. Existing files are not
decoded or verified against an earlier stored checksum.

## Two different logs

| File | Purpose |
|----|----|
| `inat_download_manifest.csv` | Photo-level inventory: one row per examined image, including excluded/unselected/error rows |
| `inat_download_manifest_run_log.csv` | Execution log: one row per requested taxon/query group |

The manifest records IDs, license and attribution, photo order,
available dimensions, observation metadata, source, requested size,
paths, statuses, bytes, checksums, retrieval timestamp, and reuse
notice. `retrieved_at` is when metadata for that row was processed, not
a measured download-completion time.

The run log records UTC run/query start times, query finish time,
checkpoint time, elapsed seconds for each taxon/query (including
requests, waiting, downloads, and report writing up to the checkpoint),
package version, parameters, counts, photo
success/existing/failure/exclusion counts, destination, and stopping
reason. Incomplete runs have no query-finish time. UTC timestamps are
query execution dates, distinct from observation dates.

``` r
View(report)
attr(report, "run_summary")
table(report$status)
downloaded <- report[status %in% c("ok", "skipped")]
```

Each invocation replaces its selected report paths. To preserve separate
runs:

``` r
tag <- format(Sys.time(), "%Y%m%d_%H%M%S")
report <- download_inat_photos(
  taxon_name = "Ipomoea purpurea", maxresults = 10,
  dest_dir = "downloads/purpurea",
  csv_path = paste0("downloads/photo_manifest_", tag, ".csv"),
  run_log_path = paste0("downloads/run_log_", tag, ".csv")
)
```

## What is still missing

1.  **Previous-log resume:** load a previous selection and verify
    existing files against their recorded paths/checksums; retry
    missing/failed images without querying a changing dataset again.
2.  **Collect new observations:** explicitly exclude previously
    successful observation IDs and fill a new quota. This is different
    from resuming.
3.  **A metadata-preserving selection downloader:** a convenient public
    function to download a saved selection and update its log without
    manual joins.
4.  **Report history/append policies:** preserve multiple runs
    automatically, with clear replace/append/version behavior
    independent of image overwrite.
5.  **Retries and validation:** transient HTTP retry/backoff, decoded
    image checks, per-download duration/completion timestamps, and
    downloaded-image dimensions.
6.  **Bulk metadata backend and sampling:** AWS snapshots, indexed
    queries, explicit snapshot identity, and reproducible
    random/stratified selection.

These are planned features, not existing arguments. In particular,
`resume_report`, `exclude_previous`, and a dedicated saved-selection
downloader have not been implemented.

See the [Open Data
documentation](https://github.com/inaturalist/inaturalist-open-data),
[media reuse
guidance](https://help.inaturalist.org/en/support/solutions/articles/151000169918),
and [API recommended
practices](https://www.inaturalist.org/pages/api+recommended+practices).
