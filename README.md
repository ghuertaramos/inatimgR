# inatimgR

[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.24797654.svg)](https://doi.org/10.5281/zenodo.24797654)
[![AI skill](https://img.shields.io/badge/AI%20skill-Claude%20%26%20Codex-8A2BE2.svg)](vignettes/getting-started.md#use-with-an-ai-assistant)
[![R-CMD-check](https://github.com/ghuertaramos/inatimgR/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/ghuertaramos/inatimgR/actions/workflows/R-CMD-check.yaml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE.md)
[![Status: experimental](https://img.shields.io/badge/status-experimental-orange.svg)](CONTRIBUTING.md)
[![Usage guide](https://img.shields.io/badge/docs-usage%20guide-blue.svg)](vignettes/getting-started.md)

An R package with an optional **AI skill for Claude and Codex** to turn
natural-language requests into image queries, previews, and downloads.
[Set up the skill](vignettes/getting-started.md#use-with-an-ai-assistant).

Download iNaturalist observation images and metadata with filters for species,
observation quality, photo licenses, dates, and geographic areas. Image files
come from AWS Open Data by default; observations are selected through the
iNaturalist API.

The package follows the idea of the earlier
[Inat_Images script](https://github.com/ghuertaramos/Inat_Images), with a new
implementation. It adds reusable R functions, candidate previews, observation
quotas after filtering, multiple-photo options, progress reporting, and logs
with individual photo properties. Version [0.1.0](https://github.com/ghuertaramos/inatimgR/releases/tag/v0.1.0)
is available as an initial public pre-release. Ongoing development uses `develop`.

## 1. Install

```r
install.packages("remotes") # if needed
remotes::install_github("ghuertaramos/inatimgR")
library(inatimgR)
```

`main` contains the release source. To try ongoing changes, install with
`remotes::install_github("ghuertaramos/inatimgR", ref = "develop")`.
For a fixed version, install with `ref = "v0.1.0"`.

## 2. Preview observations

Check the proposed selection before downloading images. This returns metadata
and planned image paths without transferring the image files.

```r
candidates <- find_inat_photos(
  taxon_name = "Ipomoea hederifolia",
  maxresults = 100,
  photo_license = c("cc0", "cc-by", "cc-by-sa")
)
View(candidates)
attr(candidates, "run_summary")
```

A preview can reveal unsuitable filters and save bandwidth. It does not verify
remote image availability or predict exact download size.

## 3. Download images

```r
report <- download_inat_photos(
  taxon_name = "Ipomoea hederifolia",
  maxresults = 1000,
  quality = "research",
  photo_license = "wikicommons",
  size = "medium"
)
```

Files are saved under a folder named after the species query, inside
`downloads/`. Spaces in the query name become underscores. Use `dest_dir` to
choose another destination.

For several species, pass a vector of names. Each receives its own observation
quota and subfolder inside a timestamped parent folder.

```r
report <- download_inat_photos(
  taxon_name = c("Ipomoea hederifolia", "Ipomoea purpurea"),
  maxresults = 100,
  photos = "all"
)
```

## Main options

### Number of observations and photos

`maxresults` is the target number of qualifying **observations per species**
(default: `100`). The package continues requesting candidates after exclusions
or failed downloads, and reports when the target cannot be reached.

- `photos = "first"` (default): one eligible image per observation, trying the
  next eligible image if a download fails.
- `photos = "all"`: all eligible images from the selected observations. Each
  photo is checked and logged separately.

There is no fixed 1,000-observation cap. Larger targets and `Inf` are supported,
subject to availability and the request budget. Discovery still uses the API;
large requests must respect iNaturalist's usage guidance.

### Observation quality

`quality` selects the observation's iNaturalist quality grade, not photographic
sharpness. Options are `"research"` (default), `"needs_id"`, `"casual"`, or
`"all"`.

### Photo licenses

`photo_license` accepts one or more license codes, or these presets:

| Option | Photos included |
| --- | --- |
| `"open"` (default) | CC0 and all six Creative Commons license types, including restricted types |
| `"wikicommons"` | CC0, CC-BY, and CC-BY-SA |
| `c("cc0", "cc-by")` | Only the explicitly listed licenses |
| `"all"` | No license filter; AWS still excludes photos without recognized CC/CC0 licenses |
| `"rights_reserved"` | Photos with no reported reuse license; requires `source = "static"` |

Explicit codes are `cc0`, `cc-by`, `cc-by-sa`, `cc-by-nd`, `cc-by-nc`,
`cc-by-nc-sa`, and `cc-by-nc-nd`. **BY** requires attribution; **NC** restricts
commercial use; **SA** places conditions on sharing adaptations; **ND** restricts
sharing adaptations. Consult the [license terms](https://creativecommons.org/cc-licenses/)
for the intended use. Observation-data licenses and photo licenses are separate.

### Image size

`size` selects an available image version. Images may be smaller than these
maximum dimensions.

| Option | Maximum dimension |
| --- | ---: |
| `"small"` | 240 px |
| `"medium"` | 500 px |
| `"large"` (default) | 1024 px |
| `"original"` | 2048 px in AWS Open Data |

Thumbnail versions are also available. See the guide for details.

### Dates and geographic filters

Use `date_from` / `date_to` for an observation date range, or `year`, `month`,
and `day` for date components.

```r
report <- download_inat_photos(
  taxon_name = "Ipomoea hederifolia",
  maxresults = 100,
  date_from = "2020-01-01",
  date_to = "2025-12-31",
  bounds = c(18, -99, 20, -97)
)
```

`bounds` is a rectangle in **south latitude, west longitude, north latitude,
east longitude** order. Use `place_id` to select an existing iNaturalist place
and its geographic boundary. Arbitrary user-supplied polygon files are not yet
supported; a bounding box is not a polygon-clipping operation.

Projects, observers, annotations, filename customization, and other API filters
are covered in the [usage guide](vignettes/getting-started.md).

## Outputs

On `develop`, reports also include favorites, identification/agreement counts,
observer IDs, upload application information when returned, and tags. Full
identification records are optional (`include_identifications = TRUE`).
Experimental API v2 discovery, public photo metadata, and sampling from a finite
preview are described in the [guide](vignettes/getting-started.md#development-metadata-and-sampling).

The photo manifest records observation/photo IDs, dates, available coordinates,
source URLs, licenses, attribution, paths, status, and checksums. A separate run
log records query settings, counts, elapsed time, and downloaded/existing bytes.

```r
attr(report, "run_summary")
attr(report, "run_totals")
```

Matching existing files are skipped by default. `overwrite = TRUE` replaces
matching files without clearing the destination directory. Previous-log resume
is not implemented yet.

## Notes on reuse and API requests

Downloading an image does not grant additional reuse rights. Follow its license
and attribution requirements. Obtain permission from the rights holder for uses
outside those terms. The package's MIT license covers its code, not photographs.
Keep observation links and attribution with any shared image dataset.

Queries are paced to respect API usage guidance. See
[iNaturalist's recommended practices](https://www.inaturalist.org/pages/api+recommended+practices)
and [media reuse guidance](https://help.inaturalist.org/en/support/solutions/articles/151000169918).
Annotations apply to observations and may not describe what every photo shows.

## Use with an AI assistant

The optional [inatimgR skill](inst/skills/inatimgr/SKILL.md) helps an assistant
turn a request into package filters, preview candidates, and interpret download
logs. For example:

> Preview 100 observations each of Ipomoea hederifolia and Ipomoea purpurea
> from 2025, with Wikimedia-compatible photo licenses and medium-sized images.

The same skill folder can be used in Claude Code and Codex. ChatGPT skill
installation depends on the product and account. The assistant needs access to
R and the package to execute downloads; otherwise it can provide R commands.
See [setup and examples](vignettes/getting-started.md#use-with-an-ai-assistant).

## Documentation and contributions

Read the [full guide](vignettes/getting-started.md), use
`?inatimgR::download_inat_photos` for function help, or see
[CONTRIBUTING.md](CONTRIBUTING.md) for reporting issues, proposing changes, and
running package checks.
