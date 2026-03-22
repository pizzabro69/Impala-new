# Impala New Site

Static website rebuild for GV Impala.

## Project Structure

- `index.html`: Homepage shell and main sections.
- `pages/`: All generated content pages (old site migration output).
- `css/style.css`: Global styling for homepage + migrated subpages.
- `js/site.js`: Shared client behavior (menu, scroll, animations, counters).
- `templates/subpage.template.html`: Canonical template for migrated pages.
- `scripts/migrate-old-pages.ps1`: Canonical migration generator.
- `tools/migrate-old-pages.ps1`: Backward-compatible wrapper to scripts.

## Conventions

- Shared behavior must live in `js/site.js` (no large inline scripts).
- Generated pages live under `pages/` with directory-based routes (`pages/<slug>/index.html`).
- Migration logic is centralized in one script (`scripts/`).
- Keep presentation in CSS, generation in scripts, and page skeletons in templates.

## Generate / Regenerate Subpages

```powershell
Set-Location "c:\Users\pizza\Documents\Code\Impala project\impala-new"
.\scripts\migrate-old-pages.ps1 -SourceRoot "c:\Users\pizza\Documents\Code\Impala project\gvimpala.nl" -DestinationRoot "c:\Users\pizza\Documents\Code\Impala project\impala-new"
```
