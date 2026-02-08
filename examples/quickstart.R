# Quickstart script for inatdlr
library(inatdlr)
library(data.table)

dir.create("data", showWarnings = FALSE, recursive = TRUE)
dir.create("downloads", showWarnings = FALSE, recursive = TRUE)

# 1) get photos metadata
fetch_metadata("photos", dest_dir = "data")

# 2) load and filter
photos <- load_photos_metadata("data/photos.csv.gz")
subset <- filter_photos(photos, licenses = c("cc0","cc-by"), limit = 50)

# 3) download
man <- download_photos(subset, dest_dir = "downloads", size = "large")
print(head(man))