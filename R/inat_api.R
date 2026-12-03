# R/inat_api.R
# Direct iNaturalist v1 client

#' @keywords internal
INAT_API_BASE <- "https://api.inaturalist.org/v1"


#' @keywords internal
.inat_build_url <- function(path, query, api_version = "v1") {
  stopifnot(is.list(query))
  query <- query[!vapply(query, is.null, logical(1))]
  
  parts <- character()
  
  for (nm in names(query)) {
    val <- query[[nm]]
    if (length(val) == 0L) next
    
    # special case: has[]=geo style filters
    if (nm == "has") {
      for (v in as.character(val)) {
        parts <- c(parts, paste0("has%5B%5D=", curl::curl_escape(v)))
      }
      next
    }
    
    # most params accept comma-separated values
    val_chr <- paste(if (is.logical(val)) tolower(as.character(val)) else as.character(val), collapse = ",")
    parts <- c(parts, paste0(nm, "=", curl::curl_escape(val_chr)))
  }
  
  qs <- paste(parts, collapse = "&")
  base <- paste0(sub("/v1$", paste0("/", api_version), INAT_API_BASE), "/", sub("^/+", "", path))
  if (nzchar(qs)) paste0(base, "?", qs) else base
}

#' @keywords internal
.inat_get_json <- function(path, query = list(),
                           timeout = 60, connect_timeout = 10,
                           user_agent = "inatimgR (R package)", api_version = "v1") {
  url <- .inat_build_url(path, query, api_version)
  
  h <- curl::new_handle()
  curl::handle_setopt(h,
                      timeout = timeout,
                      connecttimeout = connect_timeout,
                      useragent = user_agent
  )
  
  resp <- curl::curl_fetch_memory(url, handle = h)
  status <- resp$status_code
  txt <- rawToChar(resp$content %||% raw(0))
  
  if (status >= 400) {
    stop("iNat API HTTP ", status, " for: ", url, "\n", substr(txt, 1, 500), call. = FALSE)
  }
  
  jsonlite::fromJSON(txt, simplifyVector = FALSE)
}

#' @keywords internal
.inat_obs_to_photo_rows <- function(results, request_label = NA_character_, include_identifications = FALSE) {
  data.table::rbindlist(lapply(results, function(o) {
    
    obs_id <- as.integer(o$id %||% NA_integer_)
    qg     <- as.character(o$quality_grade %||% NA_character_)
    
    # matched taxon name from the observation itself
    taxon_name_returned <- as.character((o$taxon$name %||% NA_character_))
    
    # user info
    login <- as.character((o$user$login %||% o$user_login) %||% NA_character_)
    name  <- as.character((o$user$name  %||% o$user_name ) %||% NA_character_)
    coordinates <- as.numeric(unlist(o$geojson$coordinates %||% list(NA_real_, NA_real_)))
    
    # photos list
    phs <- o$photos %||% list()
    if (!length(phs)) return(NULL)
    
    data.table::rbindlist(lapply(seq_along(phs), function(j) {
      ph <- phs[[j]]
      
      # photo id is usually present as ph$id (prefer over parsing URL)
      photo_id <- as.integer(ph$id %||% NA_integer_)
      
      # choose some URL field; "url" exists in v1 responses
      img <- ph$url %||% ph$medium_url %||% ph$large_url %||% ph$square_url %||% NA_character_
      
      data.table::data.table(
        observation_id         = obs_id,
        photo_index            = as.integer(j),
        photo_id               = photo_id,
        image_url              = as.character(img),
        license_code           = as.character(ph$license_code %||% ph$license %||% NA_character_),
        photo_attribution      = as.character(ph$attribution %||% NA_character_),
        original_width         = as.numeric(ph$original_dimensions$width %||% NA_real_),
        original_height        = as.numeric(ph$original_dimensions$height %||% NA_real_),
        faves_count            = as.numeric(o$faves_count %||% NA_real_),
        identifications_count  = as.numeric(o$identifications_count %||% NA_real_),
        identification_agreements = as.numeric(o$num_identification_agreements %||% NA_real_),
        identification_disagreements = as.numeric(o$num_identification_disagreements %||% NA_real_),
        community_taxon_id     = as.numeric(o$community_taxon_id %||% o$community_taxon$id %||% NA_real_),
        observer_id            = as.numeric(o$user$id %||% NA_real_),
        upload_application_id  = as.numeric(o$oauth_application_id %||% o$application$id %||% NA_real_),
        upload_application_name = as.character(o$application$name %||% NA_character_),
        tags_json              = as.character(jsonlite::toJSON(o$tags %||% list(), auto_unbox = FALSE)),
        identifications_json   = if (include_identifications) as.character(jsonlite::toJSON(o$identifications %||% list(), auto_unbox = TRUE)) else NA_character_,
        metadata_fetched_at_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
        observation_uuid       = as.character(o$uuid %||% NA_character_),
        observed_on            = as.character(o$observed_on %||% NA_character_),
        longitude              = coordinates[1],
        latitude               = coordinates[2],
        positional_accuracy    = as.numeric(o$positional_accuracy %||% NA_real_),
        annotations_json       = as.character(jsonlite::toJSON(o$annotations %||% list(), auto_unbox = TRUE)),
        observation_license    = as.character(o$license_code %||% NA_character_),
        taxon_id               = as.numeric(o$taxon$id %||% NA_real_),
        observer_login         = login,
        observer_name          = name,
        quality_grade_returned = qg,
        taxon_name_returned    = taxon_name_returned,
        request_label          = as.character(request_label)
      )
    }), fill = TRUE)
    
  }), fill = TRUE)
}
