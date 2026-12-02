# inatimgR

Query the iNaturalist API and download observation images directly from AWS Open
Data. No iNaturalist wrapper package or AWS credentials are required.

## Install and start

```r
remotes::install_github("ghuertaramos/inatimgR") # access required while private
library(inatimgR)

report <- download_inat_photos(
  taxon_name = "Ipomoea purpurea",
  maxresults = 100,
  photo_license = c("cc0", "cc-by", "cc-by-sa"),
  dest_dir = "downloads/purpurea"
)
attr(report, "run_summary")
```

`maxresults` counts qualifying **observations per requested taxon**. By default,
one eligible photo is downloaded from each observation. Set `photos = "all"`
for all eligible photos, or use `find_inat_photos()` for candidate metadata only.
Additional batches are fetched after exclusions/failures; shortfalls are reported.

Filter by taxon, project, observer, place, observation dates, bounds, annotations,
quality grade, and photo license. AWS is the default; static downloads are explicit.

## Full guide

The [getting-started vignette](vignettes/getting-started.Rmd) explains every
function and argument, with examples for selections, downloads, filters, logs,
existing files, and overwrite behavior.

To build and read the installed vignette:

```r
remotes::install_github("ghuertaramos/inatimgR", build_vignettes = TRUE)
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

Personal smoke tests, images, and local outputs belong in Git-ignored
`downloads/`. Package regression tests remain versioned in `tests/`.
