# Arguments and workflow

Target the API documented by inatimgR 0.1.0; check the installed version's help when it differs.

Development versions from 0.1.0.9001 add optional `api_version = "v2"`,
`include_identifications = TRUE`, `fetch_photo_metadata()` / `exif = TRUE`,
and `sample_inat_photos(pool, n, seed)`. Inspect installed help first. V1
remains default. Photo-page metadata is public-only, may be absent, and is not
embedded-file EXIF. Sampling is from planned observations in a saved finite
preview, not from the full database; all-photo observations get one sampling
chance. Preserve the pool and selected IDs; the high-level downloader does not
consume a saved sample. Identification counts are not accuracy guarantees.

| Request | R argument or behavior |
| --- | --- |
| Species or several species | `taxon_name = "Ipomoea hederifolia"` or a character vector |
| Known taxon ID | `taxon_id`; do not combine with `taxon_name` |
| 100 observations of each species | `maxresults = 100`; not 100 image files |
| One image per observation | `photos = "first"` (first eligible photo, with fallback after failure) |
| All eligible photos of those observations | `photos = "all"`; individual licenses may differ |
| Preview only | `find_inat_photos(...)`; omit `download` |
| AWS image files | `source = "opendata"` (default); discovery still uses the API |
| iNaturalist static files | `source = "static"`; no automatic host fallback |
| Observation quality grade | `quality = "research"`, `"needs_id"`, `"casual"`, or `"all"`; not visual image quality |
| Wikimedia-compatible licenses | `photo_license = "wikicommons"` (CC0, CC-BY, CC-BY-SA) |
| Explicit photo licenses | `photo_license = c("cc0", "cc-by")` |
| All recognized CC types | `photo_license = "open"` (default), including NC and ND restrictions |
| No license filter | `photo_license = "all"`; AWS still provides only recognized CC/CC0 photos |
| No reported reuse license | `photo_license = "rights_reserved"`, `source = "static"`; permission is required for uses not otherwise authorized |
| Image version | `size = "small"`, `"medium"`, `"large"`, or `"original"`; default large |
| Observation date range | `date_from = "2025-01-01"`, `date_to = "2025-12-31"` |
| Date components | `year`, `month`, `day` |
| Rectangle | `bounds = c(south_latitude, west_longitude, north_latitude, east_longitude)` |
| Existing iNaturalist place | `place_id`; resolve the actual ID rather than guessing |
| Project or observer | `project_id`, `user_id`; verify identifiers |
| Annotation | `annotation = c(term_id, value_id)`; applies to observation, not necessarily every image |
| Destination | `dest_dir`; default query-named folder or timestamped parent with species subfolders |
| Optional filename fields | `name_format = c("author", "id", "date")`; author is observer login; id is photo ID |
| Existing files | skipped when matching nonempty files exist; `overwrite = TRUE` replaces matching files only |
| Request budget | `max_requests = 1000` per taxon by default; not an observation cap |
| Progress | `progress = TRUE` |

Read installed help for additional named API filters. Do not override reserved pagination controls. Keep `sleep_s >= 1` and coordinate aggregate API usage across independent calls. There is no fixed 1,000-observation cap, but do not infer unlimited API use from AWS file hosting.

## Example: preview two species

```r
filters <- list(
  taxon_name = c("Ipomoea hederifolia", "Ipomoea purpurea"),
  maxresults = 100,
  photos = "first",
  photo_license = "wikicommons",
  quality = "research",
  year = 2025,
  size = "medium",
  source = "opendata"
)
candidates <- do.call(inatimgR::find_inat_photos, filters)
selected <- candidates[candidates$status == "planned", ]
attr(candidates, "run_summary")
```

## Example: execute the requested download

```r
report <- do.call(inatimgR::download_inat_photos, filters)
attr(report, "run_summary")
attr(report, "run_totals")
```

The second call queries again. The preview is not a frozen selection. `download_photos()` can transfer a saved table but is a lower-level function: it does not apply photo license filtering, top up observation quotas, or preserve the full workflow manifest by itself. Prefer the high-level workflow unless a saved-selection transfer is explicitly needed and those responsibilities are handled.

## Outputs and limits

The return value is an invisible photo-level data.table. Inspect status rather than counting all rows. Default CSVs are `inat_download_manifest.csv` and `inat_download_manifest_run_log.csv` under the destination. Preview rows can include excluded and unselected photos. Preview mode may create folders and CSVs; `write_csv = FALSE` suppresses CSV writing, not all filesystem effects.

Newly written bytes and existing bytes are separate; they exclude HTTP overhead and failed transfer traffic. Whole-run totals must not be summed across species rows. Re-running in the same destination can replace CSV reports; use a fresh destination or distinct `csv_path` and `run_log_path` when preserving runs.

Do not promise arbitrary polygon-file clipping, fuzzy/synonym name resolution, random/stratified selection, an AWS metadata-index backend, automatic retry/backoff, complete image integrity validation, or persisted manifest-based resume. Existing-file skipping does not mean collecting a new quota excluding previous observations. If the user needs one of these features, explain the limitation and keep any external processing clearly identified.

Use the package help and guide for details:
- `help("download_inat_photos", package = "inatimgR")`
- `vignette("getting-started", package = "inatimgR")` when installed with built vignettes
- https://github.com/ghuertaramos/inatimgR/blob/main/vignettes/getting-started.md
