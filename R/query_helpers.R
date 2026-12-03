.check_taxon_name <- function(name, request) {
  # Match scientific names exactly; never accept the API's fuzzy suggestions.
  for (active in c(TRUE, FALSE)) {
    found <- request("taxa", list(q = name, per_page = 200, is_active = active))$results %||% list()
    exact <- Filter(function(x) identical(tolower(trimws(x$name %||% "")),
                                         tolower(trimws(name))), found)
    if (length(exact) == 1L) return(list(status = if (isTRUE(exact[[1]]$is_active))
      "active" else "inactive", id = as.numeric(exact[[1]]$id)))
    if (length(exact) > 1L) return(list(status = "ambiguous", id = NA_real_))
  }
  list(status = "not_found", id = NA_real_)
}

.photo_stem <- function(row, format, size) {
  if (is.null(format)) return(paste(row$observation_id, row$photo_id, size, sep = "_"))
  values <- list(id = row$photo_id, observation_id = row$observation_id,
    author = row$observer_login, date = row$observed_on,
    species = row$taxon_name_returned, license = row$license_code, size = size)
  parts <- vapply(format, function(key) {
    x <- as.character(values[[key]])
    if (!length(x) || is.na(x) || !nzchar(x)) x <- "unknown"
    x <- gsub("[^A-Za-z0-9._-]+", "_", x)
    substr(x, 1, 24)
  }, character(1))
  stem <- paste(parts, collapse = "_")
  # Photo IDs distinguish images within an observation and avoid name collisions.
  if (!"id" %in% format) stem <- paste0(stem, "_", row$photo_id)
  stem
}
