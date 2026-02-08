# inatimgR

R tools to query **iNaturalist** observations and download associated photos with
practical filters (license, quality grade, annotations, bounds, and date).
Supports both:

- **iNaturalist Open Data (AWS)** for CC-licensed photos (no AWS credentials required)
- **static.iNaturalist.org** URLs when Open Data is not available (e.g., some rights-reserved cases)

> Downloads use HTTPS only. No AWS setup required.

## Install (development)

From a local checkout:

```r
# install.packages("devtools")
devtools::load_all(".")
# or install to your library:
# devtools::install_local(".")
