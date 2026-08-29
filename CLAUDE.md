# 3PO website — project notes

Porting the McGill 3PO (Public Policy and Population Health Observatory)
research group site from Squarespace (`www.3po.ca`, admin at
`holly-nazar.squarespace.com`) to Quarto. This file is project memory for
picking the work back up in a later session — update it as things change,
don't let it go stale.

Reference/template site used throughout: [MasielloGroup/MasielloGroupWebsite](https://github.com/MasielloGroup/MasielloGroupWebsite)
(a UW research group's Quarto site). Good source for patterns before
inventing something new — check there first.

## Site structure

- `_quarto.yml` — nav, theme (`litera`), footer. `format.html.resources: [images]`
  is required because `styles.css` references `images/` via CSS
  `background-image`, which Quarto's asset scanner doesn't otherwise pick up.
- `index.qmd` — homepage. Has a full-bleed hero (`.column-screen .hero-background`
  in `styles.css`) with a text box on top. **Mid-edit as of last session** —
  Sam was hand-tweaking the hero (theme switched to `litera`, hero image swapped
  to `images/pexels-photo-286344.jpeg` at 70% size, `.hero-box` background set to
  `none`) and the `.hero-title` div is currently empty with the headline text
  living outside the hero as a plain `#`/`##`. Worth checking with him before
  assuming this is finished.
- `people/index.qmd` — Faculty/Students/Postdoc/Alumni listing (Quarto `listing`
  grid, one block per `people_group`). `people/<lastname>-<firstname>/index.qmd`
  per person (24 so far).
- `projects/index.qmd` — Policy/Program/Clinical listing grid (same pattern,
  grouped by a `category` front-matter field). `projects/<slug>/index.qmd`
  per project (14 so far). Replaced the old flat `projects.qmd`.
- `images/` — site images. `images/squarespace/` holds everything pulled from
  the old site (see below) — treat it as a scratch/source pool, not final
  assets; things get copied out of it with cleaner names as they're used.
- `papers/index.qmd` — Publications page, grouped into one `##` section per
  project (14+ `listing` blocks, `sort: "date desc"`), with `toc: true` giving
  a right-hand project-jump nav for free. `papers/<citekey>.qmd` per paper —
  generated, not hand-authored (see below).

## Conventions established

- **Person avatar naming**: `images/avatar-<lastname>.<ext>`, referenced from
  *two* places in each `people/<slug>/index.qmd`: the top-level `image:`
  field (which is what the `people/index.qmd` listing grid actually reads for
  thumbnails) **and** the nested `about.image:` field (which is what the
  individual profile page's `about: {template: trestles}` uses). Both need to
  be set to the same path or the listing thumbnail silently stays blank even
  though the profile page itself looks fine.
- **People grid thumbnails**: Quarto's default grid card CSS is
  `object-fit: cover` centered, which crops the top off portrait headshots
  (heads were getting cut off). Fixed in `styles.css` with
  `.quarto-listing-container-grid .thumbnail-image { object-fit: contain !important; background-color: #f2f2f2; }`
  — needs `!important` because the theme's own rule has equal/higher
  specificity. Also bumped `image-height` to `220px` in the listing YAML.
  This same fix applies to the projects listing for free (same underlying
  Quarto markup).
- **Projects**: front matter needs `category:` (one of `"Policy Evaluation"`,
  `"Program Evaluation"`, `"Evaluation of Clinical Interventions"`) to land in
  the right section of `projects/index.qmd`. Project-specific images live
  alongside their own `index.qmd` (e.g. `projects/quebec-daycare/featured.png`),
  not in the global `images/` dir.
- **Publications pipeline**: Sam maintains a private Zotero **group library**
  ("3PO", Private membership) as the source of truth, using Better BibTeX for
  stable citekeys. He exports it to `papers/3po.bib`; `scripts/bib_to_papers.R`
  parses that with **RefManageR** and regenerates one `papers/<citekey>.qmd`
  stub per paper (title/author/date/doi front matter, `categories:` = project
  name(s) + matched 3PO co-author name(s), pulled from the Zotero item's
  `keywords` field). **Re-run this script after every re-export** (`Rscript
  scripts/bib_to_papers.R` from the repo root) — it deletes and rewrites
  every stub, so it's always safe to re-run, but nothing else regenerates it
  automatically. Both `papers/index.qmd` and each project's own `##
  Related Publications` listing (`include: {categories: "<Project Title>"}`)
  read from this same generated collection — a future per-person listing (the
  TODO already sitting in most `people/<slug>/index.qmd` files) would just be
  another `listing` filtered on the person's name category, no new pipeline
  needed.
  - The whole PubMed→Zotero pipeline is R, in `scripts/pubmed/` (converted
    from an initial Python version at Sam's request — he doesn't code in
    Python and wanted something he could actually tweak himself). Needs
    `httr2`, `xml2`, `dplyr`, `purrr`, `stringr`, `jsonlite` (all installed)
    and `RefManageR` (not installed by default — `install.packages
    ("RefManageR")`). Run order: `pubmed_search.R` (searches PubMed for
    everyone in its `PEOPLE` table, dedupes, fetches full metadata) →
    `classify.R` (tags by project / quasi-experimental method, writes
    `included.json` + a human-readable `candidate_review.md`) →
    `build_ris.R` (builds the Zotero-importable RIS from `included.json`,
    plus whatever the `QE_KEEP_PATTERN`/`QE_KEEP_LABEL` variables at the top
    pull in from the "no project match" bucket — that's the one knob most
    likely to need editing next time, since it's literally how the
    corticosteroid-RD cluster got kept). All intermediate output lives in
    `scripts/pubmed/data/` (gitignored — regenerate, don't hand-edit and
    expect it to survive).
  - Deliberately did **not** try to write into Zotero via its API — no
    integration was available in-session, and a one-time bulk seed doesn't
    need one. The RIS-file-import route (`build_ris.R` → hand the file to
    Sam → he drags it onto the group library in Zotero) worked fine and is
    the pattern to repeat for future batches.
  - `journal` is a **reserved** Quarto front-matter key (expects a structured
    citation object) — don't reuse it as a plain string field. It's folded
    into `description` instead ("Journal (Year)").
  - `_quarto.yml`'s `project.render` explicitly excludes `scripts/` — without
    that, Quarto picks up `scripts/pubmed/data/candidate_review.md` (and any
    other stray `.md`/`.qmd` under `scripts/`) as a site page.
  - Regenerating all the paper stubs while `quarto preview` is running
    reliably corrupts Quarto's Sass cache (`BadResource` / `Quarto Render
    Error` in the browser). Not a content bug — just stop and restart the
    preview server after running `bib_to_papers.R`.
  - RefManageR/the underlying `bibtex` package converts LaTeX accent macros
    to Unicode automatically for parsed *author names*, but leaves free-text
    fields (title, abstract) with the raw LaTeX -- brace-protection, `\%`,
    `\,`, `~`, inline-math comparison operators, bare accent macros. See
    `clean_latex()` in `bib_to_papers.R`; it covers everything actually
    present in `3po.bib` as of this writing, not LaTeX in general — extend
    it if a future re-export introduces an escape it doesn't handle (a
    stray literal `\` surviving into a rendered page is the tell).
  - The initial 73-paper seed came from PubMed-searching each faculty/student
    author (`Full Author Name` + McGill affiliation in `pubmed_search.R`,
    since plain surname+initial is too noisy for common names), then
    filtering to papers tied to a named project or using a quasi-experimental
    design (DD/RD/ITS/IV/SC) via `classify.R`. Sam's call: keep it scoped to
    actual 3PO projects for now, even though the discarded ~60-paper "QE
    method, no project" bucket had real signal — most notably a **supervised
    consumption sites / overdose prevention** cluster (Panagiotoglou) and a
    **Peru policy evaluations** cluster (Calderon-Anyosa), both plausible
    candidates for their own future project page.
  - Found and fixed a real bug during the original (Python) version: DOI
    extraction searched anywhere in the PubMed XML, which for records with an
    embedded reference/citation list grabbed a random *cited* paper's DOI
    instead of the article's own. The R version scopes correctly from the
    start (`./PubmedData/ArticleIdList/ArticleId` only) — if DOIs ever look
    mismatched with their journal again, check this class of bug first.

## Useful techniques (don't rediscover these)

- **Getting original-format images off Squarespace**: Squarespace's CDN
  content-negotiates format based on the `Accept` header — a normal browser
  always gets WebP back regardless of the uploaded file's real format. Fetch
  with an `Accept` header that excludes `image/webp`/`*/*` (e.g.
  `Accept: image/jpeg,image/png,image/gif,image/svg+xml`) to get the real
  JPEG/PNG back. See `scripts/pull_squarespace_images.py` — crawls
  `sitemap.xml`, scrapes every `images.squarespace-cdn.com` URL referenced on
  each page, re-downloads with that header. Idempotent, safe to re-run.
- **McGill directory photos**: department profile pages
  (`mcgill.ca/epi-biostat-occh/<name>`) embed a resized `.../styles/medium_focal__220_x_220_/public/<file>.jpg`
  thumbnail. The full-resolution original is at the same path with the
  `styles/.../public/` segment collapsed to nothing:
  `mcgill.ca/epi-biostat-occh/files/epi-biostat-occh/<file>.jpg`.
- **Live site content**: some old Squarespace pages have real detailed
  content beyond the one-line project summaries (e.g. `quebec-daycare`,
  `paid-leave-1`, `epicer`, `tabora-maternal-newborn-health-initiative`,
  `affordabledaycare`) — worth checking `www.3po.ca/<slug>` for a real page
  before writing a project/person summary from scratch.
- **Local preview**: `.claude/launch.json` has a `quarto-preview` config
  (`quarto preview --no-browser --port 4173`) for the Browser pane's
  `preview_start`.

## Known gaps / next steps

- **9 project pages are stubs** (Seat Belt Laws, GP Enrolment, Reproductive
  Health Restrictions, Ontario HPV Vaccination, TB Control in Peru,
  Team-Based Primary Care, Obstetric Intervention, Cancer Screening,
  PROSPERED) — only the one-line summary from the old "our-impact" overview
  page exists; no dedicated old page was found to port. Each has a
  `TODO(Sam)` marking it.
- **"Other Clinical Interventions"** publications bucket (5 papers: Harper/
  Strumpf/Hutcheon's regression-discontinuity work on antenatal corticosteroid
  thresholds) has no dedicated `projects/` page yet — it only exists as a
  category on the Publications page. Sam confirmed it belongs under
  "Evaluation of Clinical Interventions"; giving it a real project page is
  still open.
- **EPICER** (`projects/epicer/index.qmd`) was discovered on the live site
  but was *not* in the original projects summary list at all — needs Sam to
  confirm it's still active and whether it's really distinct from PROSPERED
  (they look different to me — EPICER is specifically about ECEC reforms
  1995–2008 — but he'd know).
- **Headshots**: most students are still on `avatar-placeholder.svg`. Faculty
  are mostly done (Carabali, Harper, Kaufman, Nandi, Strumpf, Yang have real
  photos; Koski and Panagiotoglou were sourced from McGill's directory).
  Deliberately did **not** scrape LinkedIn for photos — ToS + consent
  concerns; McGill's official directory is the approved alternative source.
- **Alumni list roster** (bottom of `people/index.qmd`) hasn't been checked
  against the current live site for staleness.
- `images/squarespace/` still has a handful of unmatched files (old
  headshots for people not on the current roster: Elgar, White, Akbari,
  Behrman are now used on the EPICER page; Murphy, Saeed, King, Richardson,
  Goddard, Batomen, Austin remain unused since they're alumni-only, no
  individual page).
- Nothing has been committed to git yet this whole project — it's all still
  working-tree changes. Ask before committing/pushing.
