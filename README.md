# inatimgR

Query the iNaturalist API and download observation images directly from AWS Open
Data.

## Installation

```r
remotes::install_github("ghuertaramos/inatimgR", upgrade = "never")
library(inatimgR)
```

## Preview a selection

Check candidates before downloading images to avoid unnecessary transfers.
Previewing requests metadata only; it does not verify image availability or
estimate exact download size.

```r
candidates <- find_inat_photos(
  taxon_name = "Ipomoea hederifolia",
  maxresults = 100,
  photo_license = c("cc0", "cc-by", "cc-by-sa")
)
attr(candidates, "run_summary")
```

## Download images

```r
report <- download_inat_photos(
  taxon_name = "Ipomoea hederifolia",
  maxresults = 1000
)
```

The default selects the first eligible image from each observation and saves
files under `downloads/Ipomoea_hederifolia/`. Set `photos = "all"` for every
eligible image from those observations. Set `dest_dir` to choose another location.

For multiple species, `maxresults` applies to each species. Default output is a
timestamped parent folder containing a subfolder per species.

```r
report <- download_inat_photos(
  taxon_name = c("Ipomoea hederifolia", "Ipomoea purpurea"),
  maxresults = 100, photos = "all",
  name_format = c("author", "id", "date")
)
attr(report, "run_summary")
attr(report, "run_totals")
```

`id` means photo ID, `author` means observer login, and `date` means observation
date. Other filename fields are `observation_id`, `species`, `license`, and
`size`. The photo ID is appended if omitted to prevent collisions. Omitting
`name_format` retains the observation-ID/photo-ID/size filename.

Names are checked against exact scientific-name matches in iNaturalist.
Unmatched/inactive/ambiguous names produce warnings and are not substituted.
Progress is shown by default; use `progress = FALSE` to suppress it.

There is no fixed 1,000-observation cap. `maxresults` accepts larger values or
`Inf`, subject to available observations and the request budget. Discovery still
uses the iNaturalist API even when image files come from AWS. Filter large
requests carefully and respect the service's usage guidance.

## Full guide

The [getting-started vignette](vignettes/getting-started.md) explains every
function and argument, with examples for selections, downloads, filters, logs,
existing files, and overwrite behavior.

To build and read the installed vignette:

```r
remotes::install_github("ghuertaramos/inatimgR", build_vignettes = TRUE, upgrade = "never")
vignette("getting-started", package = "inatimgR")
```

Vignette examples are not executed during rendering: building documentation
does not query iNaturalist or download images. `?download_inat_photos` and
`?find_inat_photos` provide function help.

## Logs and reuse rights

The photo manifest records individual image metadata, licenses, attribution,
download results, and checksums. A separate run log records UTC timestamps,
elapsed time, settings, counts, and stopping reasons.

**Downloading does not grant additional reuse rights.** Follow each photo's
license. Obtain rights-holder permission for all-rights-reserved images or uses
outside the license terms. AWS availability does not mean unrestricted reuse.

Existing matching files are skipped by default. `overwrite = TRUE` replaces
matching files, never clears a directory. Previous-log resume, automatic run
history, HTTP retry/backoff, and the bulk metadata backend remain planned.

## Development

```r
devtools::load_all(".")
source("tests/regression.R") # offline automated regression checks
```
