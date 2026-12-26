# TIPS
**Now:** 29 spots in data/hotspots.json. All 12 learner tips are placed (some as best guess, see each spot's `conflicts`).
**Done:** 10 Rio Driving School and 1 Undercover Instructor video descriptions read. Photos checked at zoom 19. DVSA top 10 added to data/coach.js as `failReasons`.
**Next:** lane arrows from Street View or the learner's instructor. Captions if someone can read them by hand.

For other agents
- "not readable" or "unknown" means nobody has seen it. Do not build or say it as fact.
- `heading` is the approach. `lat/lon` is the junction entry. `routes` pass it in that direction.
- `say` never gives a fixed lane without "check the arrows".
- No sources gave slope heights. WORLD must measure or estimate and label it.
- Only rio-10 is built. Its spots: search data/hotspots.json for rio-10 in `routes`. Build those first.
