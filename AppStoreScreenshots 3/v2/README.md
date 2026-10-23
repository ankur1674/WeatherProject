# App Store screenshots, v2

`final/` holds the ten 6.9" iPhone screenshots (1320 × 2868), in upload order:

1. Two skies. One home.
2. Your evening. Their 4 a.m.
3. Their stars, your sunshine.
4. Same moon, different cities.
5. Tap any card. Go deeper.
6. Every visit, counted down.
7. When the miles reach zero.
8. Golden hour, blue hour.
9. Their sky, at a glance. (Live Activity + Dynamic Island)
10. Raise your wrist. See their sky. (widgets + Watch)

## Sources

- `source/*.html`: one page per screenshot. Phone screens 1–8 are the real simulator
  captures in `../raw/`. The Live Activity, Dynamic Island, Next Visit sheet, widgets
  and Watch app are rebuilt in HTML from `DistanceWidget`, `VisitCountdown.swift` and
  `LDWeatherWatch`.
- `source/assets/sky/`: one continuous dawn-to-night sky, sliced into ten backgrounds.
  Regenerate with `python3 source/sky.py source/assets/sky` (numpy + Pillow).
- Fonts load from Google Fonts: Bricolage Grotesque, Instrument Serif, Nunito.

## Re-rendering a PNG

Open a page in Chromium at a 1320 × 2868 viewport, scale factor 1, and screenshot the
full page, for example with Playwright's `page.screenshot`.

Shot 10 shows "SAN" in the widgets because the widget code uses the first word of the
city name (`wFirstWord`). Shot 9 shows the full city name instead; keep the two
consistent once the widget is fixed.
