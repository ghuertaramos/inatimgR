# inatdlr

Minimal R tools to work with the **iNaturalist Open Dataset**: fetch monthly metadata
snapshots and selectively download images by `photo_id` at the size you need.

> Anonymous HTTPS only — **no AWS credentials required**.

## Install (dev)

```r
# from a local checkout:
# install.packages("devtools")
devtools::load_all(".")
# or install to your library:
# devtools::install_local(".")
```

## Quickstart

```r
library(inatdlr)
library(data.table)

# 1) Download metadata (photos.csv.gz only)
fetch_metadata("photos", dest_dir = "data")

# 2) Load and filter (e.g., CC0 + CC-BY only), take first 50
photos <- load_photos_metadata("data/photos.csv.gz")
subset <- filter_photos(photos, licenses = c("cc0","cc-by"), limit = 50)

# 3) Download selected images at 1024px (large)
man <- download_photos(subset, dest_dir = "downloads", size = "large")

head(man)
```

### Notes

- Image URLs follow `https://inaturalist-open-data.s3.amazonaws.com/photos/{photo_id}/{size}.{extension}`.
- Available sizes: `square` (75x75), `thumb` (100px), `small` (240px),
  `medium` (500px), `large` (1024px), `original` (≤2048px).
- The monthly metadata may reference some photos that were later deleted/moved;
  expect occasional 404s during download and skip them.
- For taxon/place/date filters you can join `photos.csv.gz` with
  `observations.csv.gz` and then subset; a thin helper may be added later.

## Optional: get the full bundle

```r
# One tarball with photos/observations/observers/taxa TSVs
fetch_metadata("bundle", dest_dir = "data")
# untar("data/inaturalist-open-data-latest.tar.gz", exdir = "data")
```

## License

MIT for package code. **Photo content is NOT part of this repo** and remains
copyright the original photographers under their **Creative Commons** licenses
(or CC0). If you redistribute images, include correct attribution strings.