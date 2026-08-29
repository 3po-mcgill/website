#!/usr/bin/env Rscript
#
# Search PubMed for every 3PO faculty/student's McGill-affiliated papers and
# fetch full metadata (title, authors, journal, volume/issue/pages, DOI,
# abstract) for the deduplicated set.
#
# Requires: httr2, xml2, dplyr, purrr, stringr, jsonlite (all on CRAN).
#
# Output: scripts/pubmed/data/unique_papers.json -- one record per unique
# PMID, with a `matched_people` field listing every person whose search
# turned it up (a paper co-authored by two 3PO people will list both).
#
# Usage:
#   Rscript scripts/pubmed/pubmed_search.R
#
# Re-run any time the people/ roster changes -- add a row to PEOPLE below.

library(httr2)
library(xml2)
library(dplyr)
library(purrr)
library(stringr)
library(jsonlite)

ESEARCH  <- "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi"
EFETCH   <- "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/efetch.fcgi"

# Run this script from the repo root (Rscript scripts/pubmed/pubmed_search.R).
OUT_DIR <- "scripts/pubmed/data"
if (!dir.exists(OUT_DIR)) dir.create(OUT_DIR, recursive = TRUE)

# PubMed "Full Author Name" is far more precise than surname+initial for
# common names (Yang, Davis, Hou), but still needs an affiliation filter to
# rule out namesakes elsewhere at McGill. See CLAUDE.md for why this
# particular combination was chosen.
PEOPLE <- tribble(
  ~slug,                    ~query,
  "harper-sam",             "Harper Sam[Full Author Name] AND McGill[Affiliation]",
  "kaufman-jay",             "Kaufman Jay S[Full Author Name] AND McGill[Affiliation]",
  "nandi-arijit",            "Nandi Arijit[Full Author Name] AND McGill[Affiliation]",
  "strumpf-erin",            "Strumpf Erin[Full Author Name] AND McGill[Affiliation]",
  "yang-seungmi",            "Yang Seungmi[Full Author Name] AND McGill[Affiliation]",
  "koski-alissa",            "Koski Alissa[Full Author Name] AND McGill[Affiliation]",
  "panagiotoglou-dimitra",   "Panagiotoglou Dimitra[Full Author Name] AND McGill[Affiliation]",
  "carabali-mabel",          "Carabali Mabel[Full Author Name] AND McGill[Affiliation]",
  "alcantara-melia",         "Alcantara M[Author] AND McGill[Affiliation]",
  "alsoneidar-walid",        "Al-Soneidar W[Author] AND McGill[Affiliation]",
  "arneja-jasleen",          "Arneja Jasleen[Full Author Name] AND McGill[Affiliation]",
  "calderonanyosa-renzo",    "Calderon-Anyosa R[Author] AND McGill[Affiliation]",
  "davis-laura",             "Davis Laura[Full Author Name] AND McGill[Affiliation]",
  "delgiorgio-francesca",    "del Giorgio F[Author] AND McGill[Affiliation]",
  "duran-doris",             "Duran D[Author] AND McGill[Affiliation]",
  "hetherington-erin",       "Hetherington E[Author] AND McGill[Affiliation]",
  "hou-sherry",              "Hou Sherry[Full Author Name] AND McGill[Affiliation]",
  "ishola-foluso",           "Ishola F[Author] AND McGill[Affiliation]",
  "joyce-caroline",          "Joyce C[Author] AND McGill[Affiliation]",
  "qureshi-samia",           "Qureshi Samia[Full Author Name] AND McGill[Affiliation]",
  "shiraz-mehrunnisa",       "Shiraz M[Author] AND McGill[Affiliation]",
  "socha-peter",             "Socha P[Author] AND McGill[Affiliation]",
  "sternbach-talia",         "Sternbach T[Author] AND McGill[Affiliation]",
  "windle-sarah",            "Windle Sarah[Full Author Name] AND McGill[Affiliation]",
)

pubmed_esearch <- function(term, retmax = 300) {
  resp <- request(ESEARCH) |>
    req_url_query(db = "pubmed", term = term, retmax = retmax, retmode = "json") |>
    req_user_agent("3po-website-script/1.0") |>
    req_retry(max_tries = 4) |>
    req_perform()
  resp_body_json(resp)$esearchresult$idlist |> unlist()
}

xml_text_or_na <- function(node) {
  if (is.null(node) || length(node) == 0 || is.na(node)) return(NA_character_)
  xml_text(node)
}

parse_pubmed_xml <- function(xml_doc) {
  articles <- xml_find_all(xml_doc, ".//PubmedArticle")
  map_dfr(articles, function(article) {
    pmid <- xml_text_or_na(xml_find_first(article, ".//PMID"))
    art  <- xml_find_first(article, ".//Article")

    title    <- xml_text_or_na(xml_find_first(art, "ArticleTitle"))
    journal  <- xml_text_or_na(xml_find_first(art, "Journal/Title"))
    if (is.na(journal)) journal <- xml_text_or_na(xml_find_first(art, "Journal/ISOAbbreviation"))
    volume   <- xml_text_or_na(xml_find_first(art, "Journal/JournalIssue/Volume"))
    issue    <- xml_text_or_na(xml_find_first(art, "Journal/JournalIssue/Issue"))
    pages    <- xml_text_or_na(xml_find_first(art, "Pagination/MedlinePgn"))
    year     <- xml_text_or_na(xml_find_first(art, "Journal/JournalIssue/PubDate/Year"))
    if (is.na(year)) {
      medline_date <- xml_text_or_na(xml_find_first(art, "Journal/JournalIssue/PubDate/MedlineDate"))
      if (!is.na(medline_date)) year <- str_sub(medline_date, 1, 4)
    }

    author_nodes <- xml_find_all(art, "AuthorList/Author")
    authors <- map_chr(author_nodes, function(a) {
      last <- xml_text_or_na(xml_find_first(a, "LastName"))
      fore <- xml_text_or_na(xml_find_first(a, "ForeName"))
      if (is.na(fore)) fore <- xml_text_or_na(xml_find_first(a, "Initials"))
      if (!is.na(last) && !is.na(fore)) paste0(last, ", ", fore) else last
    })
    authors <- authors[!is.na(authors)]

    # IMPORTANT: scope strictly to the article's own id block. Some records
    # (especially ones with full-text/PMC links) embed a big block of
    # *other papers'* ArticleIds inside a reference list -- searching
    # `.//ArticleId` from the article root grabs a random cited paper's DOI
    # instead of this paper's own. Cost a debugging session in the Python
    # version; don't reintroduce it here.
    doi_node <- xml_find_first(article, "./PubmedData/ArticleIdList/ArticleId[@IdType='doi']")
    doi <- xml_text_or_na(doi_node)

    abstract_nodes <- xml_find_all(article, ".//Abstract/AbstractText")
    abstract_parts <- map_chr(abstract_nodes, function(a) {
      label <- xml_attr(a, "Label")
      text <- xml_text(a)
      if (!is.na(label)) paste0(label, ": ", text) else text
    })
    abstract <- paste(abstract_parts, collapse = " ")

    tibble(
      pmid = pmid, title = title, journal = journal, volume = volume,
      issue = issue, pages = pages, year = year,
      authors = list(authors), doi = doi, abstract = abstract,
    )
  })
}

pubmed_efetch <- function(pmids) {
  chunks <- split(pmids, ceiling(seq_along(pmids) / 100))
  map_dfr(chunks, function(chunk) {
    resp <- request(EFETCH) |>
      req_url_query(db = "pubmed", id = paste(chunk, collapse = ","),
                    rettype = "abstract", retmode = "xml") |>
      req_user_agent("3po-website-script/1.0") |>
      req_retry(max_tries = 4) |>
      req_perform()
    Sys.sleep(0.4)
    parse_pubmed_xml(read_xml(resp_body_string(resp)))
  })
}

main <- function() {
  message("Searching PubMed for ", nrow(PEOPLE), " people...")

  matches <- pmap_dfr(PEOPLE, function(slug, query) {
    pmids <- pubmed_esearch(query)
    Sys.sleep(0.4)
    message(sprintf("  %-25s %d papers", slug, length(pmids)))
    if (length(pmids) == 0) return(tibble(pmid = character(), slug = character()))
    tibble(pmid = pmids, slug = slug)
  })

  unique_pmids <- unique(matches$pmid)
  message("\n", length(unique_pmids), " unique PMIDs across all people. Fetching full metadata...")

  metadata <- pubmed_efetch(unique_pmids)

  matched_people <- matches |>
    group_by(pmid) |>
    summarise(matched_people = list(slug), .groups = "drop")

  result <- metadata |>
    left_join(matched_people, by = "pmid")

  out_path <- file.path(OUT_DIR, "unique_papers.json")
  write_json(result, out_path, auto_unbox = TRUE, pretty = TRUE, na = "null")
  message("Wrote ", nrow(result), " papers to ", out_path)
}

main()
