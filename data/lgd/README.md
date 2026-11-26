# LGD geography: Andhra Pradesh

| | |
|---|---|
| **Authoritative source** | Local Government Directory (LGD), Ministry of Panchayati Raj: https://lgdirectory.gov.in/ |
| **How it was obtained** | The official download page needs a captcha, so the data came from the public daily mirror of the full LGD export: https://ramseraph.github.io/opendata/lgd/ (Parquet files) |
| **Snapshot** | Observed 23-Nov-2026, downloaded 24-Nov-2026. SHA-256 of every file matched the mirror's manifest (see `andhra_pradesh/manifest.json`). |
| **Status** | Good for development, the demo and seeding. **Before production, cross-check against an official LGD download** (OPEN_DECISIONS #5). |

## Contents

| Path | What |
|---|---|
| `raw/` | Downloaded Parquet files (all of India) + mirror metadata. Treated as untrusted input and only read by the import tool. |
| `andhra_pradesh/districts.csv` | 28 AP districts with LGD codes |
| `andhra_pradesh/mandals.csv` | 688 sub-districts (mandals) |
| `andhra_pradesh/villages.csv` | 17,957 villages, with mandal and district codes |
| `andhra_pradesh/district_summary.csv` | Mandal and village counts per district |
| `andhra_pradesh/manifest.json` | Provenance, checksums, per-pilot counts |
| `../../districts/vizianagaram/geography/` | Vizianagaram (LGD 521): 28 mandals, 983 villages |
| `../../districts/manyam/geography/` | Parvathipuram Manyam (LGD 743): 15 mandals, 967 villages |
| `../../prototype/data/lgd-geo.js` | Generated data for the clickable prototype |

## Known gaps

- **Telugu names:** LGD has local-language names for only 27 of the 1,950 pilot villages. Districts must supply them (correction requests in the portal).
- **SERP clusters and habitations** are not in LGD. They come from SERP and district lists.
- **Urban mandals:** LGD sub-districts include urban units (e.g. "Vizianagaram Urban"). SERP rural counts (660 rural mandals statewide) exclude them.
- LGD spells some names differently from SERP (e.g. "Ntr", "Sri Potti Sriramulu Nellore", "Ananthapuramu"). LGD names and codes are authoritative, and display aliases can be configured.

## Refresh

```
cd tools/lgd-import
npm ci --ignore-scripts
# 1. re-download raw/*.parquet listed in raw/download_list.json (or a new metadata.json) and verify SHA-256
node extract.mjs ../../data/lgd/raw ../..
node build_all.mjs ../../data/lgd/raw ../..
```
In the platform this becomes the **LGD sync** job. It produces a diff (new, renamed, moved, closed units) that a State Admin approves before anything changes.
