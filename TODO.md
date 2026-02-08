# inatimgR — TODO / Roadmap

## ✅ Done (major wins)
- [x] Created the GitHub repository (private) and pushed the initial codebase.
- [x] Renamed repo/folder to `inatimgR` and updated the README to match the new direction.
- [x] Fixed `DESCRIPTION` formatting so `devtools::document()` / `load_all()` works again.
- [x] Implemented multi-taxon downloads without truncating to only the first species (cap per species).
- [x] Implemented per-species subfolders for multi-taxon downloads (one folder per species).

---

## 🔥 Next priorities (recommended order)

### 0) Remove `rinat` dependency (direct iNaturalist API client)
- [ ] Implement minimal HTTP client (`inat_api_get()`) using `curl` + `jsonlite`.
- [ ] Replace `.safe_get_inat_obs()` with direct calls to iNat `/v1/observations`.
- [ ] Resolve `taxon_name` → `taxon_id` via `/v1/taxa?q=...` (and support multiple taxa).
- [ ] Add pagination/top-up logic to reliably collect enough photos without bias.
- [ ] Keep `rinat` only as an optional fallback (or remove entirely once stable).

### 1) Make license options intuitive (user-facing)
- [ ] Replace confusing `photo_license="none"` with `photo_license="rights_reserved"` (copyright).
- [ ] Keep `"none"` as a deprecated alias that warns.
- [ ] Define clear options: `"cc"` (any CC), `"cc0"`, `"wikicommons"`, `"all"`.
- [ ] Fix presets (avoid misleading names like `noncc` if it means CC-only).

### 2) Overwrite semantics (folder reset)
- [ ] Make `overwrite=TRUE` remove existing contents in `dest_dir` before downloading.
- [ ] Add safety guard to prevent deleting root/home/working directory by accident.
- [ ] Document overwrite behavior clearly in help + README.

### 3) Resume / top-up downloads using a previous report
- [ ] Add `resume_report` (path) or `resume=TRUE` + `report_path`.
- [ ] Skip already-downloaded photo_ids (status ok + file exists).
- [ ] Top-up query to reach target counts (per species for multi-taxon).
- [ ] Ensure report merging is deterministic.

### 4) Documentation + API surface cleanup
- [ ] Write full roxygen docs for `download_inat_photos()` (args + examples + license semantics).
- [ ] Decide whether to keep both `timeout` and `connect_timeout` (advanced options).
- [ ] Ensure `taxon_name` vs `query` behavior is explicit and tested.
- [ ] Add a small “FAQ / Troubleshooting” section to README (404s, rights-reserved, rate limits).

---

## Later / Nice-to-have
- [ ] Rename “manifest” terminology to “report” in user-facing outputs (and adjust argument names).
- [ ] Move run settings out of row-level columns; store in attributes or a separate metadata list.
- [ ] Add lightweight unit tests for URL builders + extension fallbacks.
- [ ] Add CI (R CMD check) when you make the repo public.
