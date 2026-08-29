#!/usr/bin/env Rscript
#
# Build a Zotero-importable RIS file from the classified papers in
# scripts/pubmed/data/included.json.
#
# By default this keeps every paper tied to a named project, PLUS any
# "quasi-experimental, no project match" paper whose title matches
# QE_KEEP_PATTERN below (tagged with QE_KEEP_LABEL) -- e.g. the antenatal
# corticosteroid regression-discontinuity cluster, which Sam confirmed
# belongs under "Evaluation of Clinical Interventions" even without its own
# project page. Edit those two variables to keep a different cluster from
# the "QE-only" bucket next time (check scripts/pubmed/data/candidate_review.md
# for what's available), or set QE_KEEP_PATTERN <- NULL to drop all QE-only
# papers and keep just the project-tagged ones.
#
# Requires: jsonlite, dplyr, purrr, stringr. Note this reads metadata
# straight from included.json -- pubmed_search.R already did a full efetch
# (title/authors/journal/volume/issue/pages/doi/abstract), so there's no
# need to hit PubMed again here.
#
# Output: scripts/pubmed/data/3po_papers.ris -- drag onto the 3PO group
# library in Zotero (select it first) to import.
#
# Usage:
#   Rscript scripts/pubmed/build_ris.R

library(jsonlite)
library(dplyr)
library(purrr)
library(stringr)

DATA_DIR <- "scripts/pubmed/data"

QE_KEEP_PATTERN <- "corticosteroid|antenatal"
QE_KEEP_LABEL   <- "Evaluation of Clinical Interventions (other)"

PERSON_LABELS <- c(
  "harper-sam" = "Sam Harper", "kaufman-jay" = "Jay Kaufman", "nandi-arijit" = "Arijit Nandi",
  "strumpf-erin" = "Erin Strumpf", "yang-seungmi" = "Seungmi Yang", "koski-alissa" = "Alissa Koski",
  "panagiotoglou-dimitra" = "Dimitra Panagiotoglou", "carabali-mabel" = "Mabel Carabali",
  "alcantara-melia" = "Melia Alcantara", "alsoneidar-walid" = "Walid Al-Soneidar",
  "arneja-jasleen" = "Jasleen Arneja", "calderonanyosa-renzo" = "Renzo Calderon-Anyosa",
  "davis-laura" = "Laura Davis", "delgiorgio-francesca" = "Francesca del Giorgio",
  "duran-doris" = "Doris Duran", "hetherington-erin" = "Erin Hetherington",
  "hou-sherry" = "Sherry Hou", "ishola-foluso" = "Foluso Ishola", "joyce-caroline" = "Caroline Joyce",
  "qureshi-samia" = "Samia Qureshi", "shiraz-mehrunnisa" = "Mehrunnisa Shiraz",
  "socha-peter" = "Peter Socha", "sternbach-talia" = "Talia Sternbach", "windle-sarah" = "Sarah Windle"
)

ris_escape <- function(s) {
  if (is.null(s) || length(s) == 0 || is.na(s)) return("")
  s |> str_replace_all("[\r\n]+", " ") |> str_trim()
}

build_ris_entry <- function(pmid, meta, tags) {
  lines <- c("TY  - JOUR")
  for (au in meta$authors[[1]]) lines <- c(lines, paste0("AU  - ", ris_escape(au)))
  if (!is.na(meta$title)) lines <- c(lines, paste0("TI  - ", ris_escape(meta$title)))
  if (!is.na(meta$journal)) lines <- c(lines, paste0("JO  - ", ris_escape(meta$journal)))
  if (!is.na(meta$year)) lines <- c(lines, paste0("PY  - ", meta$year))
  if (!is.na(meta$volume)) lines <- c(lines, paste0("VL  - ", meta$volume))
  if (!is.na(meta$issue)) lines <- c(lines, paste0("IS  - ", meta$issue))
  if (!is.na(meta$pages)) {
    parts <- str_split(meta$pages, "-")[[1]]
    lines <- c(lines, paste0("SP  - ", parts[1]))
    if (length(parts) > 1) lines <- c(lines, paste0("EP  - ", parts[2]))
  }
  if (!is.na(meta$doi)) lines <- c(lines, paste0("DO  - ", meta$doi))
  lines <- c(lines, paste0("UR  - https://pubmed.ncbi.nlm.nih.gov/", pmid, "/"))
  lines <- c(lines, paste0("AN  - ", pmid))
  if (!is.na(meta$abstract) && nzchar(meta$abstract)) {
    lines <- c(lines, paste0("AB  - ", ris_escape(meta$abstract)))
  }
  for (tag in tags) lines <- c(lines, paste0("KW  - ", tag))
  lines <- c(lines, "ER  - ")
  paste(lines, collapse = "\n")
}

main <- function() {
  included <- fromJSON(file.path(DATA_DIR, "included.json"))

  has_project <- map_lgl(included$matched_projects, ~ length(.x) > 0)
  keep_qe <- rep(FALSE, nrow(included))
  if (!is.null(QE_KEEP_PATTERN)) {
    keep_qe <- !has_project & str_detect(included$title, regex(QE_KEEP_PATTERN, ignore_case = TRUE))
  }
  final_set <- included[has_project | keep_qe, ]
  message("Final set: ", nrow(final_set), " papers (",
          sum(has_project), " project-tagged, ", sum(keep_qe), " QE-kept)")

  entries <- pmap_chr(final_set, function(...) {
    row <- list(...)
    tags <- row$matched_projects
    if (length(tags) == 0) tags <- QE_KEEP_LABEL
    tags <- c(paste0("3PO/", tags), PERSON_LABELS[unlist(row$matched_people)])
    tags <- sort(unique(tags[!is.na(tags)]))
    build_ris_entry(row$pmid, row, tags)
  })

  out_path <- file.path(DATA_DIR, "3po_papers.ris")
  writeLines(paste(entries, collapse = "\n\n"), out_path)
  message("Wrote ", length(entries), " entries to ", out_path)
}

main()
