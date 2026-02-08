# R/inat_api.R
# Minimal iNaturalist v1 client (no rinat)

#' @keywords internal
INAT_API_BASE <- "https://api.inaturalist.org/v1"

`%||%` <- function(x, y) if (is.null(x) || length(x) == 0L || all(is.na(x))) y else x

#' @keywords internal
.inat_build_url <- function(path, query) {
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
    val_chr <- paste(as.character(val), collapse = ",")
    parts <- c(parts, paste0(nm, "=", curl::curl_escape(val_chr)))
  }
  
  qs <- paste(parts, collapse = "&")
  base <- paste0(INAT_API_BASE, "/", sub("^/+", "", path))
  if (nzchar(qs)) paste0(base, "?", qs) else base
}

#' @keywords internal
.inat_get_json <- function(path, query = list(),
                           timeout = 60, connect_timeout = 10,
                           user_agent = "inatimgR (R package)") {
  url <- .inat_build_url(path, query)
  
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
.inat_obs_to_photo_rows <- function(results, request_label = NA_character_) {
  data.table::rbindlist(lapply(results, function(o) {
    
    obs_id <- as.integer(o$id %||% NA_integer_)
    qg     <- as.character(o$quality_grade %||% NA_character_)
    
    # matched taxon name from the observation itself
    taxon_name_returned <- as.character((o$taxon$name %||% NA_character_))
    
    # user info
    login <- as.character((o$user$login %||% o$user_login) %||% NA_character_)
    name  <- as.character((o$user$name  %||% o$user_name ) %||% NA_character_)
    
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
        license_code           = as.character(ph$license_code %||% ph$license %||% o$license_code %||% NA_character_),
        observer_login         = login,
        observer_name          = name,
        quality_grade_returned = qg,
        taxon_name_returned    = taxon_name_returned,
        request_label          = as.character(request_label)
      )
    }), fill = TRUE)
    
  }), fill = TRUE)
}

#' Fetch observations (v1) and return a rinat-like table
#'
#' This is *intentionally small*: only the fields your downloader bridge needs.
#'
#' @keywords internal
inat_get_obs <- function(query = NULL,
                         taxon_name = NULL,
                         taxon_id = NULL,
                         place_id = NULL,
                         quality = NULL,          # "research" / "casual" / NULL
                         geo = TRUE,
                         annotation = NULL,       # c(term_id, term_value_id)
                         year = NULL, month = NULL, day = NULL,
                         bounds = NULL,           # c(lat_min, lon_min, lat_max, lon_max)
                         photo_license = NULL,    # e.g. "any", "none", "cc0", or c("cc0","cc-by","cc-by-sa")
                         maxresults = 100,
                         per_page = 200,
                         sleep_s = 1,
                         timeout = 60,
                         connect_timeout = 10,
                         verbose = FALSE) {
  
  # conservative safeguards (matches iNat guidance about paging windows)
  if (maxresults > 10000) stop("maxresults must be <= 10000 for page/per_page pagination.", call. = FALSE)
  per_page <- min(as.integer(per_page), 200L)  # common iNat practice
  
  q <- list()
  
  if (!is.null(query))      q$q <- query
  if (!is.null(taxon_name)) q$taxon_name <- taxon_name
  if (!is.null(taxon_id))   q$taxon_id <- taxon_id
  if (!is.null(place_id))   q$place_id <- place_id
  if (!is.null(quality))    q$quality_grade <- quality
  
  if (isTRUE(geo)) q$has <- "geo"  # becomes has[]=geo
  
  if (!is.null(annotation)) {
    stopifnot(length(annotation) == 2)
    q$term_id <- as.character(annotation[1])
    q$term_value_id <- as.character(annotation[2])
  }
  
  if (!is.null(year))  q$year  <- year
  if (!is.null(month)) q$month <- month
  if (!is.null(day))   q$day   <- day
  
  if (!is.null(bounds)) {
    stopifnot(length(bounds) == 4)
    q$swlat <- bounds[1]; q$swlng <- bounds[2]
    q$nelat <- bounds[3]; q$nelng <- bounds[4]
  }
  
  # iNat supports multiple values for many params as comma-separated
  # (e.g. photo_license = "cc0,cc-by,cc-by-sa" is used in the wild). :contentReference[oaicite:4]{index=4}
  if (!is.null(photo_license)) q$photo_license <- photo_license
  
  pages <- ceiling(maxresults / per_page)
  
  out_rows <- list()
  got <- 0L
  
  for (p in seq_len(pages)) {
    q$page <- p
    q$per_page <- per_page
    
    if (isTRUE(verbose)) message("iNat API page ", p, " ...")
    
    js <- .inat_get_json("observations", q, timeout = timeout, connect_timeout = connect_timeout)
    res <- js$results %||% list()
    
    if (length(res) == 0L) break
    
    out_rows[[length(out_rows) + 1L]] <- .inat_obs_to_photo_rows(res, request_label = taxon_name %||% query %||% NA_character_)
    
    got <- got + length(res)
    if (got >= maxresults) break
    
    Sys.sleep(sleep_s)
  }
  
  dt <- data.table::rbindlist(out_rows, fill = TRUE)
  if (nrow(dt) > maxresults) dt <- dt[seq_len(maxresults)]
  dt <- dt[!is.na(image_url) & nzchar(image_url)]
  
  as.data.frame(dt)
}
