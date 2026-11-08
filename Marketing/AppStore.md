# OurSky — App Store Connect metadata

Every `{brace}` is something only you can fill in truthfully. The opening two lines of the
description are the whole thing. If they read like a press release, nobody gets to line three.

---

## App Name (30 char limit)

```
OurSky: Long Distance Weather
```
29 characters.

Alternate if you want the emotional read over the search read:
```
OurSky: Two Skies, One Home
```

---

## Subtitle (30 char limit)

```
Weather for two, miles apart
```
27 characters.

Alternates:
```
Their sky and yours, at once
Two cities on one screen
```

---

## Promotional Text (170 char limit, editable without review)

```
Golden hour in their city, midnight in yours. OurSky puts both skies on one screen so you always know what kind of day they're having.
```
133 characters. Swap this for seasonal or update messaging any time. It sits above the
description and does not require a new build.

---

## Description (4000 char limit)

```
{My person lives 8,954 km away, nine hours ahead.}

For a long time I had two weather apps on my phone and I still never knew if she was awake. I'd send "good morning" at what turned out to be 3am for her. So I built the app I actually wanted, and it's been on my home screen every day since.

OurSky puts both cities on one screen. Your temperature, theirs, and the distance sitting in between.


BOTH SKIES, ONE GLANCE

Your weather and theirs on the same card, always. Hourly for both. Five days for both. Rain, wind, air quality, dew point, pressure, UV, gusts, every number doubled up so nothing is ever only about you. Tap any card and it opens all the way into charts and detail.


WHERE THEY ARE IN THEIR DAY

Two sun arcs, side by side, showing exactly how far into the day each of you is. The app reads the gap and tells you what it means. "Your stars, their sunshine." "Both under the sun right now." And when your two sunsets land within fifteen minutes of each other, "watching the same sunset."

It'll tell you when golden hour starts in their city, so you can text them to go outside and look.

There's a moon arc too, with the phase, moonrise and moonset for both places. The moon is the one thing that's genuinely the same for both of you.


KNOWING WHEN TO REACH OUT

If it starts storming where they are, a button appears that sends them a message about it. Snow gets a different one. Freezing gets a different one again. You're not going to be checking their forecast at 2pm on a Tuesday. The app is.

Turn on a morning report and get one notification with both forecasts, at whatever hour you choose. Some people set it to the other person's morning instead of their own.

There's also an alert for when your two cities end up under the same conditions, because "it's raining on both of us right now" is a text worth sending.


ON YOUR LOCK SCREEN AND YOUR WRIST

A Live Activity with both temperatures, both rain chances and the distance, without unlocking anything. Home Screen widgets in all three sizes. And an Apple Watch app with a complication called Both Skies, so you can raise your wrist and see their weather.


WHEN THE DISTANCE CLOSES

If you're travelling to them, OurSky switches to a countdown and you get to watch the kilometres fall.

And when the two cities finally match, the whole dashboard becomes one card that says "Under the Same Sky."

I built that screen first, then spent {four months} on everything else so I'd get to use it.


THE WEATHER PART

Apple WeatherKit or Open-Meteo (HRRR and GFS), your choice, and you can set it per city. Air quality from Open-Meteo, which reads closer to ground stations than most feeds. Moon phase and rise/set are computed on device, so that part works with no network at all.

Metric or imperial. No account, no sign up.


OURSKY PREMIUM (OPTIONAL)

Everything above is free. Premium adds live storm radar over both cities when weather is moving in, and AI weather readings for each of you.

$4.99 per month or $35.99 per year, with a 3-day free trial. Payment is charged to your Apple ID at confirmation. Subscriptions renew automatically unless turned off at least 24 hours before the period ends. Manage or cancel any time in Settings.


If someone you love is a few time zones away — a partner, a parent, a best friend — this was built for you. Genuinely, it was built for one specific person, and everyone else is a bonus.

{LINK: Privacy Policy}
{LINK: Terms of Use}
```

Roughly 3,300 characters, comfortably inside the limit.

---

## Keywords (100 char limit, comma separated, NO spaces after commas)

```
long distance,ldr,family,friends,timezone,two cities,couples,moon phase,sunrise,widget
```
86 characters. Do not repeat words already in your app name or subtitle, Apple indexes those
separately and duplicating them wastes the field. That's why "weather" and "sky" are absent.

---

## What's New (version 1.0)

```
First release.

If you find something broken, tell me. I read everything, and this app has exactly one developer, so it'll probably be me replying.
```

For future updates, keep this voice. Never write "bug fixes and performance improvements" on a
small app. Say the actual thing:

```
Moon phase and moonrise now work with no network at all, computed right on your phone.

Fixed the Live Activity showing yesterday's sunset if you left it overnight. It was a timezone bug, in an app about timezones, which I've decided is funny.
```

---

## App Review notes (App Store Connect, not public)

Reviewers will need to see the premium features or you risk a rejection for unreachable content.

```
No account or login required.

To review Premium features (Storm Radar and AI Vibe Check), please use the StoreKit sandbox. Both are visible in the app as locked cards on the main dashboard.

Storm Radar only appears when rain probability is above 30% or conditions are stormy in either city. To make it appear reliably, set the second city to somewhere currently raining, for example {city}.

The app compares two locations. On first launch, onboarding asks for your location and a second city. Any city can be typed in manually, location permission is not required to use the app.
```

---

## Before you submit, verify

1. **Do not mention Partner Sync anywhere.** `FeatureFlags.partnerLocationSharing` is `false`
   in [ContentView.swift](LDWeather/ContentView.swift), so the pairing UI is hidden from
   Settings, skipped in onboarding, and pulled from the paywall. Advertising a feature the
   reviewer cannot find is a straight rejection. It's absent from this copy on purpose. Add it
   back to the description in the same release you flip the flag, not before.

2. **Prices.** The copy says $4.99/month and $35.99/year, taken from
   [Products.storekit](LDWeather/Products.storekit). Confirm those match App Store Connect,
   not just your local config file, before submitting.

3. **The 3-day trial.** Description says "with a 3-day free trial." The paywall correctly hides
   it from users who aren't eligible, but the App Store description can't do that, so this
   wording is deliberately factual rather than promissory. Make sure the introductory offer is
   actually configured in App Store Connect, since the local `.storekit` file has no bearing on
   production.

4. **Privacy nutrition label.** AI Vibe Check POSTs city names, partner names and conditions to
   your Cloudflare worker in [AIService.swift](LDWeather/AIService.swift). That has to be
   declared. "No account, no sign up" is accurate and is all the description claims. Don't
   upgrade it to "we collect nothing."

5. **Screenshots.** `AppStoreScreenshots/final/` is now 1284x2778 (6.7"). Apple also wants a
   6.9" set for current devices, so re-run `compose.py` at 1320x2868 as well, or the upload
   will scale awkwardly.

---

## Keeping it human

Things I kept out on purpose. If you edit, don't put them back:

- **Em dashes.** There isn't one in the description.
- **"Seamlessly", "effortlessly", "revolutionary", "empower", "elevate", "in today's world".**
- **Rule of three.** "Simple, beautiful and powerful" is the single clearest AI tell in app
  copy.
- **Feature lists with checkmark emoji.** Every section here is prose with a real thought in
  it instead.

Things doing the human work, keep at least half: the 3am text, "you're not going to be
checking their forecast at 2pm on a Tuesday," building the reunion screen first, "I've decided
is funny," and the last line about one specific person. That closing line is the most valuable
sentence in the listing. Don't let anyone talk you into cutting it for being unprofessional.
