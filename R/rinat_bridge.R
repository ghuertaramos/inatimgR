# Bridge between rinat API output and the iNaturalist Open Dataset (AWS)
# NOTE: This script assumes you already sourced/loaded download.R which defines:
# - VALID_SIZES
# - opendata_photo_url()
# - attribution()
# - download_photos()

# ---- helpers: parse photo id + extension from api URLs ----

#' Extract iNaturalist photo_id from an image URL
#'
#' Works for both static.iNaturalist and Open Data URLs, e.g.:
#'   https://static.inaturalist.org/photos/71002344/large.jpg?1581761020
#'   https://inaturalist-open-data.s3.amazonaws.com/photos/71002344/large.jpg
#'
#' @param urls Character vector of image URLs.
#' @return Integer vector of photo_id (NA if not parsable).
#' @export
photo_id_from_url <- function(urls) {
  if (length(urls) == 0L) return(integer())
  ids <- sub(".*/photos/([0-9]+)/.*", "\\1", urls)
  has <- grepl("/photos/[0-9]+/", urls)
  ids[!has] <- NA_character_
  as.integer(ids)
}

#' Extract file extension from an iNaturalist image URL
#'
#' Strips any query string and returns the lowercase extension (e.g. "jpg",
#' "jpeg", "png").
#'
#' @param urls Character vector of image URLs.
#' @return Character vector of extensions, NA if not parsable.
#' @export
extension_from_url <- function(urls) {
  if (length(urls) == 0L) return(character())
  base <- sub("\\?.*$", "", urls)
  ext  <- sub("^.*\\.([A-Za-z0-9]+)$", "\\1", base)
  has  <- grepl("\\.[A-Za-z0-9]+$", base)
  ext[!has] <- NA_character_
  tolower(ext)
}

# ---- quality + license normalization ----

.normalize_quality <- function(quality) {
  if (is.null(quality) || is.na(quality) || !nzchar(quality)) {
    return(list(requested = NA_character_, rinat = NULL))
  }
  q <- tolower(trimws(quality))

  # user-friendly aliases
  if (q %in% c("researchgrade", "research-grade", "research_grade", "research")) {
    return(list(requested = "researchgrade", rinat = "research"))
  }
  if (q %in% c("casual")) {
    return(list(requested = "casual", rinat = "casual"))
  }
  if (q %in% c("all", "all_q", "allq", "any")) {
    # rinat: quality=NULL returns research + needs_id + casual
    return(list(requested = "all", rinat = NULL))
  }

  stop("Invalid quality: ", quality,
       ". Use 'researchgrade' (default), 'casual', or 'all'.")
}

.normalize_license <- function(photo_license) {
  # NULL means "no filter" (all licenses)
  if (is.null(photo_license) || is.na(photo_license) || !nzchar(photo_license)) {
    return(list(requested = "all_l", rinat = NULL, multi = FALSE))
  }

  pl_raw <- trimws(photo_license)
  pl_low <- tolower(pl_raw)

  # your presets
  if (pl_low %in% c("all_l", "all", "alll")) {
    return(list(requested = "all_l", rinat = NULL, multi = FALSE))
  }
  if (pl_low %in% c("noncc", "all_cc", "cc")) {
    # rinat "any" = any CC license variant
    return(list(requested = "noncc", rinat = "any", multi = FALSE))
  }
  if (pl_low %in% c("wikicommons", "wikimedia", "commons")) {
    # Commons-acceptable set: CC0, CC-BY, CC-BY-SA
    return(list(requested = "wikicommons",
                rinat = c("CC0", "CC-BY", "CC-BY-SA"),
                multi = TRUE))
  }

  # pass-through rinat values: "any", "none", or a single CC variant
  allowed <- c("ANY", "NONE",
               "CC0", "CC-BY", "CC-BY-SA", "CC-BY-NC",
               "CC-BY-ND", "CC-BY-NC-SA", "CC-BY-NC-ND")

  if (pl_low %in% c("any", "none")) {
    return(list(requested = pl_low, rinat = pl_low, multi = FALSE))
  }

  pl_up <- toupper(pl_raw)
  if (pl_up %in% allowed) {
    return(list(requested = pl_up, rinat = pl_up, multi = FALSE))
  }

  stop("Invalid photo_license: ", photo_license,
       ". Use a rinat value (CC0/CC-BY/.../any/none) or presets: noncc, wikicommons, all_l.")
}

.safe_get_inat_obs <- function(...) {
  if (!requireNamespace("rinat", quietly = TRUE)) {
    stop("Package 'rinat' is required. Please install it.")
  }
  out <- tryCatch(
    rinat::get_inat_obs(...),
    error = function(e) NULL
  )
  if (is.null(out)) return(data.frame())
  out
}

sanitize_species <- function(x) {
  x <- as.character(x)
  x[is.na(x) | !nzchar(x)] <- "unknown_species"
  # spaces + unsafe chars -> underscore
  gsub("[^A-Za-z0-9._-]+", "_", x)
}


# ---- photos table builder ----

#' Build an Open Data-ready photos table from rinat observations
#'
#' @param obs data.frame/data.table from rinat::get_inat_obs() with at least `image_url`.
#' @return data.table with photo_id, extension, api_url, license_code,
#'   observer_name, observer_login, attribution, plus (when available)
#'   quality_grade_returned and observation_id.
#' @export
photos_from_rinat <- function(obs) {
  if (!"image_url" %in% names(obs)) {
    stop("Input must have an 'image_url' column (e.g. from rinat::get_inat_obs()).")
  }

  dt <- data.table::as.data.table(obs)

  # Core extracted fields
  dt[, api_url   := image_url]
  dt[, photo_id  := photo_id_from_url(image_url)]
  dt[, extension := extension_from_url(image_url)]

  pick_first <- function(cols, nm) {
    hit <- intersect(cols, nm)
    if (length(hit)) hit[1L] else NULL
  }

  lic_col   <- pick_first(c("license", "photo_license", "license_code"), names(dt))
  name_col  <- pick_first(c("user.name", "user_name", "user.name.x"), names(dt))
  login_col <- pick_first(c("user.login", "user_login", "user.login.x"), names(dt))
  id_col    <- pick_first(c("id", "observation_id"), names(dt))
  qg_col    <- pick_first(c("quality_grade", "quality_grade_returned"), names(dt))

  dt[, license_code := if (!is.null(lic_col)) as.character(get(lic_col)) else NA_character_]
  dt[, observer_name := if (!is.null(name_col)) as.character(get(name_col)) else NA_character_]
  dt[, observer_login := if (!is.null(login_col)) as.character(get(login_col)) else NA_character_]
  dt[, observation_id := if (!is.null(id_col)) as.integer(get(id_col)) else NA_integer_]
  dt[, quality_grade_returned := if (!is.null(qg_col)) as.character(get(qg_col)) else NA_character_]

  dt <- dt[!is.na(photo_id) & !is.na(extension)]

  if (!nrow(dt)) {
    return(data.table::data.table(
      photo_id       = integer(),
      extension      = character(),
      api_url        = character(),
      license_code   = character(),
      observer_name  = character(),
      observer_login = character(),
      attribution    = character(),
      observation_id = integer(),
      quality_grade_returned = character()
    ))
  }

  dt[, attribution := attribution(
    observer_name  = observer_name,
    observer_login = observer_login,
    license_code   = license_code
  )]

  out <- dt[, .(
    photo_id,
    extension,
    api_url,
    license_code,
    observer_name,
    observer_login,
    attribution,
    observation_id,
    quality_grade_returned
  )]

  out <- out[, .SD[1L], by = .(photo_id, extension)]
  out[]
}

# ---- main download wrapper ----

#' Download photos from iNaturalist via the Open Dataset (AWS)
#'
#' (docstring omitted here for brevity in this “whole script” paste; keep yours)
#'
#' @export
download_inat_photos <- function(taxon_name      = NULL,
                                 query           = NULL,
                                 photo_license   = "any",
                                 quality         = "research",
                                 geo             = TRUE,
                                 annotation      = NULL,
                                 year            = NULL,
                                 month           = NULL,
                                 day             = NULL,
                                 bounds          = NULL,
                                 maxresults      = 100,
                                 dest_dir        = "downloads",
                                 size            = "large",
                                 download        = TRUE,
                                 overwrite       = FALSE,
                                 timeout         = 60,
                                 connect_timeout = 10,
                                 verbose         = FALSE,
                                 write_csv       = TRUE,
                                 csv_path        = NULL,
                                 ...) {
  
  # Requires helpers already defined in your script:
  # .normalize_quality(), .normalize_license(), .safe_get_inat_obs()
  # photos_from_rinat(), download_photos(), VALID_SIZES
  # opendata_photo_url(), static_photo_url()
  # (download_photos MUST support source = c("opendata","static"))
  
  if (!requireNamespace("data.table", quietly = TRUE)) stop("Package 'data.table' is required.")
  if (!requireNamespace("fs", quietly = TRUE)) stop("Package 'fs' is required.")
  if (!requireNamespace("cli", quietly = TRUE)) stop("Package 'cli' is required.")
  if (!requireNamespace("rinat", quietly = TRUE)) stop("Package 'rinat' is required.")
  
  # ---- normalize quality + license (this is why wikicommons works) ----
  qnorm <- .normalize_quality(quality)
  lnorm <- .normalize_license(photo_license)
  
  # If user explicitly requests rights-reserved, warn and force static
  force_static <- is.character(lnorm$rinat) && length(lnorm$rinat) == 1L && identical(lnorm$rinat, "none")
  if (isTRUE(force_static)) {
    cli::cli_alert_warning(
      "photo_license = 'none' returns rights-reserved (copyrighted) photos. Static iNaturalist URLs will be used. Make sure you have permission to download/use these images."
    )
  }
  
  size_l <- match.arg(tolower(size), VALID_SIZES)
  
  # ---- get observations (handles wikicommons multi-query) ----
  obs_list <- list()
  
  tax_vec <- if (is.null(taxon_name)) NA_character_ else as.character(taxon_name)
  if (length(tax_vec) == 0L) tax_vec <- NA_character_
  
  # multi-taxon flag (MUST be inside the function)
  is_multi_taxa <- length(tax_vec) > 1L && !all(is.na(tax_vec))
  
  # helper to run one rinat query safely
  .one_query <- function(taxon, lic) {
    .safe_get_inat_obs(
      query         = query,
      taxon_name    = if (is.na(taxon)) NULL else taxon,
      photo_license = lic,
      quality       = qnorm$rinat,
      geo           = geo,
      annotation    = annotation,
      year          = year,
      month         = month,
      day           = day,
      bounds        = bounds,
      maxresults    = maxresults,
      ...
    )
  }
  
  if (isTRUE(lnorm$multi)) {
    # e.g. wikicommons => CC0, CC-BY, CC-BY-SA
    for (tx in tax_vec) {
      for (lic in lnorm$rinat) {
        o <- .one_query(tx, lic)
        if (is.data.frame(o) && nrow(o) > 0L) {
          o$species_requested <- if (is.na(tx)) NA_character_ else tx
          o$license_filter_used <- lic
          obs_list[[length(obs_list) + 1L]] <- o
        }
      }
    }
    
    if (!length(obs_list)) {
      stop("Your search returned zero results. Either your species of interest has no records or you entered an invalid search.")
    }
    
    obs <- data.table::rbindlist(lapply(obs_list, data.table::as.data.table),
                                 use.names = TRUE, fill = TRUE, ignore.attr = TRUE)
    
    # IMPORTANT: cap TOTAL rows before parsing photos so you don't download > maxresults
    # if (nrow(obs) > maxresults) obs <- obs[seq_len(maxresults)]
    obs <- as.data.frame(obs)
    
  } else {
    # single license mode (including "any"/"none"/NULL/CC variants/noncc/all presets via lnorm$rinat)
    # if multiple taxa were provided, query each and combine (so species column is sensible)
    if (length(tax_vec) > 1L && !all(is.na(tax_vec))) {
      for (tx in tax_vec) {
        o <- .one_query(tx, lnorm$rinat)
        if (is.data.frame(o) && nrow(o) > 0L) {
          o$species_requested <- tx
          obs_list[[length(obs_list) + 1L]] <- o
        }
      }
      if (!length(obs_list)) {
        stop("Your search returned zero results. Either your species of interest has no records or you entered an invalid search.")
      }
      obs <- data.table::rbindlist(lapply(obs_list, data.table::as.data.table),
                                   use.names = TRUE, fill = TRUE, ignore.attr = TRUE)
      # if (nrow(obs) > maxresults) obs <- obs[seq_len(maxresults)]
      obs <- as.data.frame(obs)
    } else {
      obs <- rinat::get_inat_obs(
        query         = query,
        taxon_name    = if (all(is.na(tax_vec))) NULL else tax_vec[1],
        photo_license = lnorm$rinat,
        quality       = qnorm$rinat,
        geo           = geo,
        annotation    = annotation,
        year          = year,
        month         = month,
        day           = day,
        bounds        = bounds,
        maxresults    = maxresults,
        ...
      )
      if (!is.null(taxon_name) && length(taxon_name) == 1L) obs$species_requested <- as.character(taxon_name)
    }
  }
  
  if (!"image_url" %in% names(obs)) stop("rinat output must contain 'image_url'.")
  
  obs <- obs[obs$image_url != "" & !is.na(obs$image_url), , drop = FALSE]
  if (!nrow(obs)) {
    cli::cli_alert_warning("No observations with image_url; nothing to do.")
    return(invisible(data.table::data.table()))
  }
  
  # ---- parse photos + attach species mapping (optional) ----
  photos <- photos_from_rinat(obs)
  if (!nrow(photos)) {
    cli::cli_alert_warning("No photos could be parsed from image_url; nothing to do.")
    return(invisible(data.table::data.table()))
  }
  
  # If obs had species_requested, attach it by photo_id (best-effort)
  if ("species_requested" %in% names(obs)) {
    sp_map <- data.table::as.data.table(obs)[, .(
      photo_id = photo_id_from_url(image_url),
      species  = as.character(species_requested)
    )]
    sp_map <- sp_map[!is.na(photo_id)]
    sp_map <- sp_map[, .SD[1L], by = photo_id]
    photos <- merge(photos, sp_map, by = "photo_id", all.x = TRUE)
  }
  
  photos <- data.table::as.data.table(photos)
  
  photos[, `:=`(
    quality_requested = qnorm$requested,
    license_requested = lnorm$requested,
    geo_requested     = as.logical(geo)
  )]
  
  # Decide per-row source:
  # - if user asked "none" => force static
  # - else if license_code missing/blank => treat as rights-reserved => static
  # - else => opendata
  photos[, download_source := ifelse(
    force_static, "static",
    ifelse(is.na(license_code) | !nzchar(license_code), "static", "opendata")
  )]
  
  # preview/download URL in manifest (matches what downloader will try first)
  ext_first <- function(ext) {
    ext <- tolower(ifelse(is.na(ext) | !nzchar(ext), "", ext))
    if (!nzchar(ext)) "jpg" else ext
  }
  
  photos[, ext_preview := vapply(extension, ext_first, character(1))]
  
  photos[, aws_url := ifelse(
    download_source == "static",
    static_photo_url(photo_id, size = size_l, ext = ext_preview),
    opendata_photo_url(photo_id, size = size_l, ext = ext_preview)
  )]
  
  # ---- cap after parsing photos ----
  photos <- data.table::as.data.table(photos)
  
  # If we have species labels (multi-taxon case), cap PER species.
  # Otherwise, keep the original global cap behavior.
  if ("species" %in% names(photos) && length(tax_vec) > 1L && !all(is.na(tax_vec))) {
    
    # de-dup within species
    photos <- unique(photos, by = c("species", "photo_id"))
    
    # deterministic ordering then cap per species
    data.table::setorder(photos, species, photo_id)
    photos <- photos[, head(.SD, maxresults), by = species]
    
  } else {
    
    # single taxon / no species column: de-dup globally and cap globally
    photos <- unique(photos, by = "photo_id")
    data.table::setorder(photos, photo_id)
    if (nrow(photos) > maxresults) photos <- photos[seq_len(maxresults)]
  }
  
  
  # ---- manifest-only mode ----
  if (!isTRUE(download)) {
    fs::dir_create(dest_dir)
    
    manifest <- photos[, {
      sp_dir <- if (is_multi_taxa && "species" %in% names(photos)) sanitize_species(species) else NULL
      .(
        photo_id,
        size = size_l,
        ext  = ext_preview,
        aws_url,
        path = as.character(fs::path(dest_dir, sp_dir, sprintf("%s_%s.%s", photo_id, size_l, ext_preview))),
        status = "planned",
        api_url,
        license_code,
        observer_name,
        observer_login,
        attribution,
        observation_id,
        quality_grade_returned,
        quality_requested,
        license_requested,
        geo_requested,
        species
      )
    }]
    
    if (isTRUE(write_csv)) {
      if (is.null(csv_path)) csv_path <- file.path(dest_dir, "inat_download_manifest.csv")
      fs::dir_create(dirname(csv_path))
      data.table::fwrite(manifest, csv_path)
      cli::cli_inform(paste0("Wrote manifest CSV to: ", csv_path))
    }
    
    return(invisible(manifest[]))
  }
  
  # ---- download (opendata + static), then stitch (THIS fixes your “static doesn’t download” issue) ----
  fs::dir_create(dest_dir)
  
  man_list <- list()
  
  if (is_multi_taxa && "species" %in% names(photos)) {
    
    for (sp in unique(photos$species)) {
      sp2 <- sanitize_species(sp)
      sp_dir <- file.path(dest_dir, sp2)
      fs::dir_create(sp_dir)
      
      ph_sp <- photos[species == sp]
      
      # opendata
      if (any(ph_sp$download_source == "opendata")) {
        ph <- ph_sp[download_source == "opendata", .(photo_id, extension)]
        man_list[[paste0("opendata__", sp2)]] <- download_photos(
          ph,
          dest_dir        = sp_dir,
          size            = size_l,
          source          = "opendata",
          overwrite       = overwrite,
          timeout         = timeout,
          connect_timeout = connect_timeout,
          verbose         = verbose
        )
      }
      
      # static
      if (any(ph_sp$download_source == "static")) {
        ph <- ph_sp[download_source == "static", .(photo_id, extension)]
        man_list[[paste0("static__", sp2)]] <- download_photos(
          ph,
          dest_dir        = sp_dir,
          size            = size_l,
          source          = "static",
          overwrite       = overwrite,
          timeout         = timeout,
          connect_timeout = connect_timeout,
          verbose         = verbose
        )
      }
    }
    
  } else {
    
    # single-taxon / no species info: keep old behavior
    if (any(photos$download_source == "opendata")) {
      ph <- photos[download_source == "opendata", .(photo_id, extension)]
      man_list[["opendata"]] <- download_photos(
        ph, dest_dir = dest_dir, size = size_l, source = "opendata",
        overwrite = overwrite, timeout = timeout, connect_timeout = connect_timeout, verbose = verbose
      )
    }
    
    if (any(photos$download_source == "static")) {
      ph <- photos[download_source == "static", .(photo_id, extension)]
      man_list[["static"]] <- download_photos(
        ph, dest_dir = dest_dir, size = size_l, source = "static",
        overwrite = overwrite, timeout = timeout, connect_timeout = connect_timeout, verbose = verbose
      )
    }
  }
  
  manifest_raw <- data.table::rbindlist(man_list, use.names = TRUE, fill = TRUE, ignore.attr = TRUE)
  if ("url" %in% names(manifest_raw)) data.table::setnames(manifest_raw, "url", "aws_url")
  
  
  # normalize downloader output column name -> aws_url
  if ("url" %in% names(manifest_raw)) data.table::setnames(manifest_raw, "url", "aws_url")
  
  # join metadata back
  meta_cols <- c("photo_id","api_url","license_code","observer_name","observer_login",
                 "attribution","observation_id","quality_grade_returned",
                 "quality_requested","license_requested","geo_requested","species")
  meta_cols <- intersect(meta_cols, names(photos))
  
  manifest <- merge(
    manifest_raw,
    photos[, ..meta_cols],
    by = "photo_id",
    all.x = TRUE
  )
  
  # ensure size/ext columns exist even if downloader returned slightly different schema
  if (!"size" %in% names(manifest)) manifest[, size := size_l]
  if (!"ext"  %in% names(manifest)) manifest[, ext  := NA_character_]
  
  if (isTRUE(write_csv)) {
    if (is.null(csv_path)) csv_path <- file.path(dest_dir, "inat_download_manifest.csv")
    fs::dir_create(dirname(csv_path))
    data.table::fwrite(manifest, csv_path)
    cli::cli_inform(paste0("Wrote manifest CSV to: ", csv_path))
  }
  
  invisible(manifest[])
}
