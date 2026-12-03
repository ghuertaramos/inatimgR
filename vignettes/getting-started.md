Using inatimgR: functions, filters, downloads, and logs
================

Functions, filters, photo selection, and download reports. Examples make
live requests when run; they are not executed when the guide is built.

`main` holds reviewed release source; `develop` holds ongoing changes.
The first public release is prepared as `0.1.0`, with tag `v0.1.0` to be
created when published. Development then uses `0.1.0.9000`. Install a
published version tag for reproducibility, or use `ref = "develop"` to
test ongoing work. See [the contribution
guide](https://github.com/ghuertaramos/inatimgR/blob/main/CONTRIBUTING.md)
for the version and branch policy.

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
| `maxresults` | `100` | Target qualifying observations per requested name/query group; accepts Inf |
| `photos` | `"first"` | `first` or `all` eligible photos per observation |
| `source` | `"opendata"` | AWS Open Data; use `static` only explicitly |
| `size` | `"large"` | `square`, `thumb`, `small`, `medium`, `large`, `original` |
| `dest_dir` | `NULL` | Default: downloads/query_name for one query, or downloads/inatimgR_TIMESTAMP with species subfolders for multiple names |
| `download` | `TRUE` | FALSE plans candidates without checking remote image availability |
| `overwrite` | `FALSE` | TRUE replaces matching files; never clears the destination |
| `write_csv` | `TRUE` | Save the photo manifest and run log |
| `csv_path` | `NULL` | Defaults to `<dest_dir>/inat_download_manifest.csv` |
| `run_log_path` | `NULL` | Defaults to the manifest filename stem plus `_run_log.csv` |
| `timeout` | `60` | Per-HTTP-request timeout in seconds |
| `connect_timeout` | `10` | Connection timeout in seconds |
| `sleep_s` | `1` | Minimum gap between discovery requests; must be at least one second |
| `max_requests` | `1000` | Discovery request budget per requested taxon/query group; configurable, accepts Inf |
| `verbose` | `FALSE` | Print download URLs |
| `progress` | `TRUE` | Show name checks, batch messages, and observation progress |
| `name_format` | `NULL` | Filename fields: author, id, observation_id, date, species, license, size |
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
`connect_timeout`, `verbose`, and `progress`. It returns download
results; it does not automatically retain the entire candidate table or
write a report. `filter_photos()` also accepts `photo_ids` and `limit`
(photo rows, not observation quotas).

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

## Name checks and zero-result queries

Names are compared to scientific names returned by the iNaturalist
taxonomy search, ignoring case and surrounding spaces. Fuzzy results and
synonyms are not automatically substituted. A unique active exact match
is queried by its ID. Inactive, ambiguous, or unmatched names are
skipped with an explanatory warning. An unmatched search is not proof
that the name is scientifically invalid or absent from every taxonomic
source. Check spelling, synonyms, and the iNaturalist taxonomy yourself.

For a matched taxon with zero eligible results, an additional unfiltered
observation query distinguishes no observations from observations that
fail these filters. Failed image transfers are distinguished from an
empty filtered API query. Diagnostics and resolved IDs are saved in the
run log. These checks add validation requests, counted separately from
discovery batches.

## Folders and filenames

When `dest_dir` is omitted, a single taxon uses
`downloads/Ipomoea_hederifolia/`. Multiple taxa use a timestamped
`downloads/inatimgR_YYYYMMDD_HHMMSS/` parent and one species subfolder
each. For custom queries the label uses query text, project, observer,
or inatimgR. An explicit `dest_dir` preserves the previous folder
behavior.

``` r
report <- download_inat_photos(
  taxon_name = "Ipomoea hederifolia", maxresults = 100,
  name_format = c("author", "id", "date")
)
# Example: observerlogin_123456789_2024-06-15.jpg
# Alternative: name_format = c("id", "license")
```

`author` is the observation user’s login, not a verified photographer
identity; retain the API photo attribution in the manifest for credit.
`date` is the observation date, `id` is the photo ID, and
`observation_id` is its parent observation. Fields may also include
`species`, `license`, and `size`. Missing values become `unknown`;
unsafe characters become underscores and individual fields are shortened
to keep filenames manageable. A photo ID is appended if not explicitly
included. Default filenames remain
`observationID_photoID_size.extension`.

Different image sizes can produce the same custom filename if `size` is
omitted. Use separate destinations or include `size` when keeping
multiple resolutions. Changing the naming scheme changes which existing
paths are recognized.

## Progress and byte totals

`progress = TRUE` reports name checking, API batches, qualifying
observations, and elapsed time. A finite target gets an observation
progress bar; `Inf` has no finite completion percentage. Counts are
successful observations, not photo rows. `progress = FALSE` suppresses
progress; license notices/warnings remain.

Run logs record `bytes_downloaded` (successful image-file bytes newly
written) and `bytes_existing` separately. Whole-invocation totals are
repeated in `run_bytes_downloaded`, `run_bytes_existing`, and
`run_elapsed_seconds`. These are not wire-traffic measurements: HTTP
overhead, failed attempts, and unrelated destination files are excluded.
Repeated whole-run totals should not be summed across species rows. Live
checkpoints have per-query totals; whole-run totals are finalized after
normal completion.

``` r
attr(report, "run_totals")
# bytes_downloaded / 1024^2 converts bytes to MiB.
```

## Limits, previews, and concurrency

There is no fixed 1,000-observation limit. `maxresults = 5000` is valid;
`maxresults = Inf` continues until exhaustion or the discovery request
budget. The default `max_requests = 1000` is a per-query request budget,
not a 1,000-photo cap. Cursor pagination avoids the API’s ordinary
page-number window. This does not make bulk API traversal unrestricted:
discovery always uses iNaturalist, including taxonomy and availability
checks. Recommended practices ask for about one request per second and
around 10,000 API requests daily across your work. Use exports or the
future AWS metadata backend for genuinely large selections. Static media
downloads also remain subject to iNaturalist’s media limits.

Preview with `find_inat_photos()` before transferring images. This can
reveal name/filter problems and unwanted selections, saving image
bandwidth, but it still consumes API requests and cannot promise exact
availability or byte size. Review `status == "planned"` rows and their
licenses before downloading.

The package processes requested species sequentially. For external
concurrency, keep **API discovery sequential** and then parallelize
AWS-only file downloads from reviewed, saved candidate tables. Use a
small bounded worker pool and separate destinations/reports, then join
results to candidate metadata. Do not run simultaneous discovery
processes whose independent one-second delays exceed the aggregate API
budget, or share a report path between workers.

``` r
# Metadata discovery: one request stream, not parallel API clients.
taxa <- c("Ipomoea hederifolia", "Ipomoea purpurea")
plans <- lapply(taxa, function(sp) {
  Sys.sleep(1) # space consecutive independent discovery calls
  find_inat_photos(taxon_name = sp, maxresults = 100, write_csv = FALSE)
})
jobs <- lapply(seq_along(plans), function(i) list(
  photos = plans[[i]][status == "planned"],
  destination = file.path("downloads/parallel", gsub(" ", "_", taxa[i]))
))
jobs <- Filter(function(job) nrow(job$photos) > 0, jobs)
# A portable two-worker example. Only AWS file transfers run in parallel.
cl <- parallel::makeCluster(2)
tryCatch({
  results <- parallel::parLapply(cl, jobs, function(job) {
    inatimgR::download_photos(job$photos, dest_dir = job$destination,
                            source = "opendata", progress = FALSE)
  })
}, finally = parallel::stopCluster(cl))
```

This uses the installed package on each worker and does not fill
observation shortfalls after failed transfers. It is a low-level
download workflow: merge photo metadata into each result and save
separate reports. For an initial single preview call containing all
taxa, progress/limits are centrally coordinated; for separate calls
above, rate timing resets, so the example spaces calls by at least a
second. A central scheduler is needed for concurrent API clients.

## Development metadata and sampling

These additions are available on `develop` starting with `0.1.0.9001`,
not in the published `v0.1.0` tag. Install with `ref = "develop"` to try
them.

### Expanded observation metadata

Photo reports now retain `faves_count`, `identifications_count`,
`identification_agreements`, `identification_disagreements`,
`community_taxon_id`, `observer_id`, `upload_application_id`,
`upload_application_name`, `tags_json`, and `metadata_fetched_at_utc`.
Missing values mean the response did not supply the information.
Observation metadata repeats across photos of the same observation;
deduplicate by observation ID before calculating observation totals.
Favorites reflect engagement, not verified identification accuracy.

Set `include_identifications = TRUE` to retain identification records in
`identifications_json`. Records can contain identifier, taxon,
current/withdrawn state, category, and date information; available
fields vary by API version. Agreement counters are API-provided metrics,
not a new confidence score or a guarantee that an identification is
correct. Taxon-specific identifier activity thresholds and minimum
agreement rules are not yet implemented.

``` r
candidates <- find_inat_photos(
  user_id = "ghuertaramos", maxresults = 10,
  include_identifications = TRUE
)
```

`user_id` selects observations made by that observer. It does not mean
that the observer identified every record or owns every attached photo.
Identifier search is a different filter and its support must be checked
for the API version.

### Experimental API v2 discovery

``` r
candidates <- find_inat_photos(
  user_id = "ghuertaramos", maxresults = 10,
  api_version = "v2", include_identifications = TRUE
)
```

V1 remains the default. V2 observation requests use explicit field
selection, including nested photo fields needed by the download
workflow. Taxon-name validation still uses v1. This is not a blanket
migration of every endpoint. Additional API filters are not
interchangeable across versions; unsupported parameters may fail rather
than being silently converted. Reserved `fields` and pagination controls
cannot be overridden.

### Photo-page metadata and EXIF

The photographed subject’s observation date/location, the submission
application, and the camera’s original EXIF are different sources of
information. iNaturalist stores photo metadata separately; served image
files are not a reliable way to recover the metadata shown on the
website. Its current photo helper restricts metadata visible to
logged-out visitors, and the v2 photo schema does not expose a general
EXIF field. See the upstream [photo
helper](https://github.com/inaturalist/inaturalist/blob/main/app/helpers/photos_helper.rb)
and [v2 photo
schema](https://github.com/inaturalist/iNaturalistAPI/blob/main/openapi/schema/response/photo.js).

The optional helper reads only publicly visible photo-page metadata. It
does not authenticate, recover removed EXIF, or read local image files.
Most camera fields may be unavailable even when visible in your
logged-in browser. It requires `xml2` only when used, makes one paced
website request per unique photo, and records errors individually.
Website layout changes can affect the parser.

``` r
install.packages("xml2") # optional dependency for photo-page metadata
selected <- candidates[candidates$status == "planned", ]
photo_metadata <- fetch_photo_metadata(selected)
data.table::fwrite(photo_metadata, "photo_metadata.csv")
# The same helper accepts a download report or a vector of photo IDs.

report <- download_inat_photos(
  user_id = "ghuertaramos", maxresults = 2, exif = TRUE
)
attr(report, "photo_metadata")
```

`exif = TRUE` attaches the table and writes a separate
`_photo_metadata.csv` beside the manifest when CSV writing is enabled.
This also works with a preview. Only planned, successfully downloaded,
or skipped-existing photos are requested.
`metadata_status = "not_publicly_available"` does not mean the original
photo lacked EXIF. `metadata_json` preserves public field/value pairs
without guessing units or treating photo-page data as embedded file
EXIF. Metadata helper request counts and elapsed time are in its
`request_summary` attribute; they are separate from the observation API
and image-transfer totals in the main run log.

### Query filters, quotas, and random selection

For `user_id = "ghuertaramos", maxresults = 1000`, the
observer/date/quality and other supported API filters constrain the
server query first. The package then checks individual photo licenses
and download outcomes locally, requesting more observations as needed
until 1,000 qualify or the search/budget ends. The target counts
observations, not image files.

The default selection walks **ascending observation IDs**, not the
latest observations or observed-date order. This is now recorded as
`selection_order` in the run log. Filtering a completed
1,000-observation report afterwards can reduce it below 1,000; those
external filters do not automatically trigger top-up.

V2 documents a `random` server sort, but this workflow does not use it:
the ID cursor relies on ordered pages. Repeated random pages with an ID
cursor are not a defensible uniform sample of the full eligible dataset.

Use the new helper to sample **observations from a saved finite
preview**:

``` r
pool <- find_inat_photos(
  user_id = "ghuertaramos", maxresults = 5000,
  photo_license = "wikicommons", write_csv = FALSE
)
sampled <- sample_inat_photos(pool, n = 1000, seed = 42)
attr(sampled, "sampling_summary")
data.table::fwrite(pool, "candidate_pool.csv")
data.table::fwrite(sampled, "sampled_photos.csv")
```

This selects up to 1,000 distinct observations per species/request label
from planned rows, retains all planned photos of selected observations,
and restores the caller’s random-number state. It does not download
images. A preview with `photos = "first"` plans one photo per
observation; `photos = "all"` retains all eligible planned photos
without giving multi-photo observations extra chances of selection. The
first 5,000 eligible observations are a restricted sampling frame, not
all matching iNaturalist observations. A seed does not reproduce
changing live data: preserve the candidate pool and selected IDs.

To transfer this exact selection, use `download_photos(sampled, ...)` as
in the low-level workflow above, then join its results to saved
candidate metadata. That transfer does not automatically replace failed
observations or write the full high-level manifest. Calling
`download_inat_photos()` again would run a new query and would not
preserve the sample. Full-database seeded sampling with automatic top-up
remains future work.

## Use with an AI assistant

The optional `inatimgr` skill translates natural-language requests into
calls to the package. It contains instructions and an argument
reference, not a trained model or a separate downloader. R, inatimgR,
network access, and a writable destination are needed to execute
downloads. Without these, an assistant can still prepare a script for
you to run.

The versioned source is `inst/skills/inatimgr/` in this repository.
Installed R packages include the folder at
`system.file("skills", "inatimgr", package = "inatimgR")`. Installing
the R package does not activate an assistant skill.

### Claude Code and Codex

Copy the **whole folder**, including `references/` and `agents/`, into
the appropriate skill directory in the project where you want to use it:

| Assistant | Project location | Explicit invocation |
|----|----|----|
| Claude Code | `.claude/skills/inatimgr/` | `/inatimgr` followed by your request |
| Codex | `.agents/skills/inatimgr/` | `$inatimgr` followed by your request |

Both products can also select relevant installed skills automatically.
Their personal skill directories let you reuse a skill across projects;
see the [Claude Code
documentation](https://code.claude.com/docs/en/skills) and [Codex skill
documentation](https://developers.openai.com/codex/skills).

For example, run this R code from the target project’s root after
installing an inatimgR version that includes the skill:

``` r
skill_source <- system.file("skills", "inatimgr", package = "inatimgR")
# Alternatively, from this repository: skill_source <- "inst/skills/inatimgr"
stopifnot(dir.exists(skill_source))
skill_parent <- file.path(".claude", "skills")
# For Codex instead: skill_parent <- file.path(".agents", "skills")
skill_target <- file.path(skill_parent, "inatimgr")
if (dir.exists(skill_target)) stop("A skill already exists here; review it before replacing.")
dir.create(skill_parent, recursive = TRUE, showWarnings = FALSE)
stopifnot(file.copy(skill_source, skill_parent, recursive = TRUE))
stopifnot(file.exists(file.path(skill_target, "SKILL.md")))
```

Copies do not update automatically when the R package changes. Replace
your copy deliberately when upgrading, and retain any local
customizations.

### ChatGPT and Claude chat

Where custom skills are supported, use the product’s skill-upload
interface to import the complete `inatimgr` folder in its accepted
format. In ChatGPT, this is under **Plugins \> Skills \> Add \> Upload
from your computer**, when available. Availability and installation
differ across accounts and products; see [Skills in
ChatGPT](https://help.openai.com/en/articles/20001066-skills-in-chatgpt)
and [Claude’s skill
overview](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/overview).
A chat environment may lack R or network access even after loading a
skill. In that case, ask for commands to run locally. A repository URL
alone neither installs the skill nor grants access to a private
repository.

### Example requests

> Preview 100 observations each of Ipomoea hederifolia and Ipomoea
> purpurea from 2025, with Wikimedia-compatible photo licenses and
> medium-sized images.

> Download all eligible photos from 20 research-grade observations of
> Ipomoea hederifolia, using CC0 or CC-BY licenses. Keep the default AWS
> source.

> Explain why my download stopped below the requested quota, using the
> run log.

The skill distinguishes observations from photo counts, checks the
installed API, preserves per-photo licenses, and recommends previews
before large transfers. A preview-only request does not authorize an
image download. An explicit download request can proceed without another
confirmation step. The high-level download queries again; a preview is
not an immutable saved selection. No species names or geographic
identifiers should be silently substituted. Review the generated filters
and keep the resulting manifest.

## Installation prompts and local documentation preview

`remotes::install_github()` may ask whether to update dependencies.
Answer the update prompt first, then wait for the normal R prompt before
entering another command. To skip optional dependency upgrades, pass
`upgrade = "never"`; this is an option of remotes, not an inatimgR
setting. On Windows, restart R before updating a loaded package such as
curl, whose DLL may be locked.

To rebuild this guide locally without downloading images:

``` r
dir.create("downloads/vignette-preview", recursive = TRUE, showWarnings = FALSE)
html <- rmarkdown::render(
  "vignettes/getting-started.Rmd",
  output_format = "html_vignette",
  output_dir = "downloads/vignette-preview"
)
utils::browseURL(normalizePath(html))
```

These commands require the repository as the working directory and
installed knitr/rmarkdown. All guide chunks have eval=FALSE; rendering
is not a live API/download test. For installed documentation, use
`vignette("getting-started", package = "inatimgR")` after installing
with `build_vignettes = TRUE`.
