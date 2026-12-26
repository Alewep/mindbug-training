# Global card catalog

`catalog.json` is the canonical catalog. Each card has one stable, simple English snake_case ID, numeric game characteristics, a mechanic ID, `names.fr` / `names.en`, and `effects.fr` / `effects.en`. English display names are provisional translations unless explicitly verified against the official English card; `english_name_status` tracks that distinction. IDs are descriptive and must remain stable even if a translation changes.

`legacy_ids.json` maps the historical v1–v3 card IDs to v4 IDs. Historical snapshots remain unchanged. Models trained on old IDs are not directly compatible with the new catalog or game rules.
