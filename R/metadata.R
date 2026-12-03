.inat_v2_fields <- function(include_identifications = FALSE) {
  scalar <- c("id", "uuid", "quality_grade", "observed_on", "license_code",
    "positional_accuracy", "faves_count", "identifications_count",
    "num_identification_agreements", "num_identification_disagreements",
    "community_taxon_id", "oauth_application_id", "tags")
  fields <- stats::setNames(rep(list(TRUE), length(scalar)), scalar)
  fields$geojson <- list(type = TRUE, coordinates = TRUE)
  fields$user <- list(id = TRUE, login = TRUE, name = TRUE)
  fields$taxon <- list(id = TRUE, name = TRUE)
  fields$application <- list(id = TRUE, name = TRUE)
  fields$photos <- list(id = TRUE, url = TRUE, license_code = TRUE,
    attribution = TRUE, original_dimensions = list(width = TRUE, height = TRUE))
  fields$annotations <- list(controlled_attribute_id = TRUE, controlled_value_id = TRUE)
  if (include_identifications) fields$identifications <- list(id = TRUE, current = TRUE,
    category = TRUE, created_at = TRUE, disagreement = TRUE,
    user = list(id = TRUE, login = TRUE), taxon = list(id = TRUE, name = TRUE, rank = TRUE))
  as.character(jsonlite::toJSON(fields, auto_unbox = TRUE))
}

.photo_page_text <- function(url, timeout, connect_timeout) {
  h <- curl::new_handle(timeout = timeout, connecttimeout = connect_timeout,
    useragent = "inatimgR (public photo metadata)", followlocation = TRUE)
  r <- curl::curl_fetch_memory(url, handle = h)
  if (r$status_code != 200L) stop("Photo page HTTP ", r$status_code)
  rawToChar(r$content)
}

.parse_photo_metadata <- function(html) {
  doc <- xml2::read_html(html)
  rows <- xml2::xml_find_all(doc,
    "//tr[th and td[contains(concat(' ', normalize-space(@class), ' '), ' ui ')]]")
  values <- lapply(rows, function(row) list(
    field = trimws(xml2::xml_text(xml2::xml_find_first(row, "./th"))),
    value = trimws(xml2::xml_text(xml2::xml_find_first(row, "./td")))))
  values
}

#' Fetch publicly visible metadata from iNaturalist photo pages
#'
#' Retrieves metadata displayed on public photo pages, not EXIF embedded in local
#' image files. The website may restrict metadata to logged-in viewers; this
#' function does not authenticate or bypass restrictions. It does not download images.
#' @param photos A download/preview data.frame containing photo_id, or a vector of photo IDs.
#' @param sleep_s Minimum seconds between photo-page requests; at least one.
#' @param timeout Request timeout in seconds.
#' @param connect_timeout Connection timeout in seconds.
#' @param progress Report progress.
#' @return A data.table with one row per unique photo ID, source URL, retrieval
#'   timestamp, status, error_message, and metadata_json (field/value records).
#'   Missing metadata does not establish that the original photo lacked EXIF.
#' @author Guillermo Huerta Ramos
#' @details Requires optional xml2. Makes one paced website request per unique
#'   photo, so use it selectively. Website layout can change independently of
#'   the API. No camera or location fields are guaranteed. Errors are recorded
#'   per photo. The caller may save the result with data.table::fwrite().
#' @seealso [download_inat_photos()]
#' @examples
#' \dontrun{
#' candidates <- find_inat_photos(taxon_id = 47126, maxresults = 2)
#' metadata <- fetch_photo_metadata(candidates[candidates$status == "planned", ])
#' }
#' @export
fetch_photo_metadata <- function(photos, sleep_s = 1, timeout = 60,
    connect_timeout = 10, progress = TRUE) {
  if (!requireNamespace("xml2", quietly = TRUE)) stop("Install xml2 to fetch photo-page metadata.")
  if (!is.numeric(sleep_s) || length(sleep_s) != 1L || !is.finite(sleep_s) || sleep_s < 1)
    stop("sleep_s must be at least one second.")
  if (is.data.frame(photos)) {
    if (!"photo_id" %in% names(photos)) stop("photos must contain photo_id.")
    photos <- photos$photo_id
  }
  if (is.numeric(photos)) {
    if (anyNA(photos) || any(!is.finite(photos) | photos < 1 | photos != floor(photos)))
      stop("Use positive integer photo IDs.")
    photos <- format(photos, scientific = FALSE, trim = TRUE)
  }
  ids <- unique(as.character(photos))
  if (anyNA(ids) || any(!grepl("^[1-9][0-9]*$", ids))) stop("Use positive integer photo IDs.")
  rows <- list(); started <- Sys.time(); last <- NULL
  for (id in ids) {
    if (!is.null(last)) Sys.sleep(max(0, sleep_s - as.numeric(difftime(Sys.time(), last, units = "secs"))))
    last <- Sys.time()
    url <- paste0("https://www.inaturalist.org/photos/", id, "?locale=en")
    if (isTRUE(progress)) message("Fetching public metadata for photo ", id)
    error <- NA_character_
    values <- tryCatch(.parse_photo_metadata(.photo_page_text(url, timeout, connect_timeout)),
      error = function(e) { error <<- conditionMessage(e); NULL })
    rows[[length(rows) + 1L]] <- data.table::data.table(photo_id = as.numeric(id),
      metadata_source_url = url,
      metadata_fetched_at_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
      metadata_status = if (!is.na(error)) "error" else if (length(values)) "ok" else "not_publicly_available",
      error_message = error,
      metadata_json = as.character(jsonlite::toJSON(values %||% list(), auto_unbox = TRUE)))
  }
  out <- if (length(rows)) data.table::rbindlist(rows) else data.table::data.table(
    photo_id = numeric(), metadata_source_url = character(), metadata_fetched_at_utc = character(),
    metadata_status = character(), error_message = character(), metadata_json = character())
  attr(out, "request_summary") <- list(requests = length(ids),
    elapsed_seconds = as.numeric(difftime(Sys.time(), started, units = "secs")))
  out
}

#' Sample observations from an existing photo preview
#'
#' Selects distinct observations uniformly without replacement from the planned
#' rows in a finite preview. This does not sample the whole live iNaturalist database.
#' @param candidates A preview data.frame with observation_id, photo_id, and status.
#' @param n Positive integer observation target per species (request label).
#' @param seed Nonnegative integer random seed. The caller's RNG state is restored.
#' @return A data.table of selected photo rows, retaining all planned photos for
#'   each sampled observation. The sampling_summary attribute reports pool and
#'   selected observation counts. Workflow run-summary attributes are not copied.
#' @author Guillermo Huerta Ramos
#' @details Selection is per species when that column exists, otherwise across
#'   the entire preview. The default preview selects in ascending observation-ID
#'   order: a truncated pool can therefore be biased. Save the pool, seed, and
#'   selected IDs. Download failures are not automatically topped up by this function.
#' @seealso [find_inat_photos()], [download_photos()]
#' @examples
#' pool <- data.frame(observation_id = 1:5, photo_id = 11:15, status = "planned")
#' selected <- sample_inat_photos(pool, n = 2, seed = 42)
#' @export
sample_inat_photos <- function(candidates, n, seed = 1L) {
  if (!is.data.frame(candidates) || !all(c("observation_id", "photo_id", "status") %in% names(candidates)))
    stop("Use a preview with observation_id, photo_id, and status.")
  for (x in list(n, seed)) if (!is.numeric(x) || length(x) != 1L || !is.finite(x) || x != floor(x))
    stop("n and seed must be single integers.")
  if (n < 1 || seed < 0 || seed > .Machine$integer.max) stop("Invalid n or seed.")
  dt <- data.table::as.data.table(as.data.frame(candidates))
  dt <- dt[which(dt$status == "planned"), ]
  if (anyNA(dt$observation_id)) stop("Observation IDs cannot be missing.")
  had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  if (had_seed) previous <- get(".Random.seed", envir = .GlobalEnv)
  on.exit(if (had_seed) assign(".Random.seed", previous, envir = .GlobalEnv) else
    if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) rm(".Random.seed", envir = .GlobalEnv), add = TRUE)
  set.seed(seed)
  groups <- if ("species" %in% names(dt)) split(seq_len(nrow(dt)),
    match(dt$species, unique(dt$species))) else list(seq_len(nrow(dt)))
  rows <- list(); summaries <- list()
  for (index in groups) {
    group <- dt[index, ]; ids <- unique(group$observation_id)
    chosen <- ids[sample.int(length(ids), min(n, length(ids)))]
    rows[[length(rows) + 1L]] <- group[group$observation_id %in% chosen, ]
    summaries[[length(summaries) + 1L]] <- data.table::data.table(
      species = if ("species" %in% names(group) && nrow(group)) as.character(group$species[1]) else NA_character_,
      pool_observations = length(ids), selected_observations = length(chosen),
      target_observations = n, seed = seed)
  }
  out <- data.table::rbindlist(rows, use.names = TRUE, fill = TRUE)
  if (!length(rows)) out <- dt
  attr(out, "sampling_summary") <- data.table::rbindlist(summaries, fill = TRUE)
  out
}
